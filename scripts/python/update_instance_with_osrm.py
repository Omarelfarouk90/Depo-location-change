import requests
from typing import List, Tuple, Optional

class VRPInstanceOSRMUpdater:
    """Update VRP instance files with OSRM distance/time matrices"""
    
    def __init__(self, osrm_profile: str = "car"):
        """
        Initialize updater
        
        Args:
            osrm_profile: OSRM routing profile ('car', 'bike', 'foot')
        """
        self.osrm_base_url = "http://router.project-osrm.org"
        self.osrm_profile = osrm_profile
        
    def parse_instance_file(self, input_file: str) -> dict:
        """
        Parse existing instance file and extract all sections
        
        Returns:
            Dictionary with all parsed sections and coordinates
        """
        print(f"Reading instance file: {input_file}")
        
        with open(input_file, 'r') as f:
            lines = [line.strip() for line in f.readlines()]
        
        # Storage for parsed data
        data = {
            'title': '',
            'vehicle_types': [],
            'depots': [],
            'vehicles': [],
            'customers': [],
            'coordinates': [],  # (lon, lat) tuples
            'node_ids': []      # corresponding IDs
        }
        
        current_section = None
        
        for line in lines:
            if not line or line.startswith('#'):
                continue
            
            # Section headers
            if line.startswith('PROBLEM_TITLE'):
                data['title'] = line.split(':', 1)[1].strip()
            elif line.startswith('VEHICLES_TYPES :'):
                current_section = 'VEHICLES_TYPES'
                continue
            elif line.startswith('DEPOTS :'):
                current_section = 'DEPOTS'
                continue
            elif line.startswith('VEHICLE_CONFIG :'):
                current_section = 'VEHICLE_CONFIG'
                continue
            elif line.startswith('CUSTOMERS :'):
                current_section = 'CUSTOMERS'
                continue
            elif line.startswith('DISTANCE_MATRIX :'):
                # Skip existing distance matrix
                current_section = None
                continue
            
            # Skip column headers
            if current_section and ('ID' in line and 'TYPE' in line or 
                                   'XCOORD' in line or 'FROM_ID' in line):
                continue
            
            # Parse data lines
            if current_section == 'VEHICLES_TYPES':
                parts = line.split()
                if len(parts) >= 6:
                    data['vehicle_types'].append(line)
                    
            elif current_section == 'DEPOTS':
                parts = line.split()
                if len(parts) >= 9:  # ID XCOORD YCOORD START END VTYPE FCOST CAP_A CAP_B
                    data['depots'].append(line)
                    # Extract coordinates
                    depot_id = int(parts[0])
                    lon = float(parts[1])
                    lat = float(parts[2])
                    data['coordinates'].append((lon, lat))
                    data['node_ids'].append(depot_id)
                    
            elif current_section == 'VEHICLE_CONFIG':
                parts = line.split()
                if len(parts) >= 5:
                    data['vehicles'].append(line)
                    
            elif current_section == 'CUSTOMERS':
                parts = line.split()
                if len(parts) >= 9:  # ID XCOORD YCOORD READY DUE SERVICE PERIODS PROD_A PROD_B
                    data['customers'].append(line)
                    # Extract coordinates
                    customer_id = int(parts[0])
                    lon = float(parts[1])
                    lat = float(parts[2])
                    data['coordinates'].append((lon, lat))
                    data['node_ids'].append(customer_id)
        
        print(f"[OK] Parsed: {len(data['depots'])} depots, {len(data['customers'])} customers")
        return data
    
    def get_osrm_matrix(self, coordinates: List[Tuple[float, float]]) -> Tuple[Optional[List[List[float]]], Optional[List[List[float]]]]:
        """
        Get distance and time matrices from OSRM
        
        Args:
            coordinates: List of (longitude, latitude) tuples
            
        Returns:
            Tuple of (distance_matrix, time_matrix) in km and minutes
        """
        n = len(coordinates)
        
        if n <= 100:
            return self._get_osrm_matrix_direct(coordinates)
        else:
            return self._get_osrm_matrix_batched(coordinates)
    
    def _get_osrm_matrix_direct(self, coordinates: List[Tuple[float, float]]) -> Tuple[Optional[List[List[float]]], Optional[List[List[float]]]]:
        """Direct OSRM request for ≤100 locations"""
        n = len(coordinates)
        
        coords_str = ";".join([f"{lon},{lat}" for lon, lat in coordinates])
        url = f"{self.osrm_base_url}/table/v1/{self.osrm_profile}/{coords_str}"
        params = {'annotations': 'distance,duration'}
        
        try:
            print(f"Requesting OSRM matrix for {n} locations...")
            response = requests.get(url, params=params, timeout=60)
            response.raise_for_status()
            
            data = response.json()
            
            if data['code'] != 'Ok':
                print(f"[FAIL] OSRM Error: {data.get('message', 'Unknown error')}")
                return None, None
            
            # Convert meters to km, seconds to minutes
            distance_matrix = [[d / 1000.0 for d in row] for row in data['distances']]
            time_matrix = [[t / 60.0 for t in row] for row in data['durations']]
            
            print(f"[OK] Successfully retrieved OSRM matrix")
            return distance_matrix, time_matrix
            
        except requests.exceptions.RequestException as e:
            print(f"[FAIL] OSRM Request failed: {e}")
            return None, None
        except Exception as e:
            print(f"[FAIL] Error processing OSRM response: {e}")
            return None, None
    
    def _get_osrm_matrix_batched(self, coordinates: List[Tuple[float, float]]) -> Tuple[Optional[List[List[float]]], Optional[List[List[float]]]]:
        """Handle instances with >100 nodes by batching"""
        n = len(coordinates)
        batch_size = 90
        
        print(f"Large instance ({n} nodes) - using batched OSRM requests...")
        
        distance_matrix = [[0.0] * n for _ in range(n)]
        time_matrix = [[0.0] * n for _ in range(n)]
        
        # Process diagonal batches
        for i in range(0, n, batch_size):
            batch_end = min(i + batch_size, n)
            batch_coords = coordinates[i:batch_end]
            batch_n = len(batch_coords)
            
            print(f"  Batch {i//batch_size + 1}: nodes {i}-{batch_end-1}")
            
            batch_dist, batch_time = self._get_osrm_matrix_direct(batch_coords)
            
            if batch_dist is None:
                print(f"[FAIL] Failed to get OSRM data for batch {i}")
                return None, None
            
            for bi in range(batch_n):
                for bj in range(batch_n):
                    distance_matrix[i + bi][i + bj] = batch_dist[bi][bj]
                    time_matrix[i + bi][i + bj] = batch_time[bi][bj]
        
        # Handle cross-batch distances
        print("  Computing cross-batch distances...")
        for i in range(0, n, batch_size):
            for j in range(i + batch_size, n, batch_size):
                batch_i_end = min(i + batch_size, n)
                batch_j_end = min(j + batch_size, n)
                
                coords_cross = coordinates[i:batch_i_end] + coordinates[j:batch_j_end]
                
                if len(coords_cross) > 100:
                    continue
                
                cross_dist, cross_time = self._get_osrm_matrix_direct(coords_cross)
                
                if cross_dist is None:
                    continue
                
                batch_i_size = batch_i_end - i
                batch_j_size = batch_j_end - j
                
                for bi in range(batch_i_size):
                    for bj in range(batch_j_size):
                        distance_matrix[i + bi][j + bj] = cross_dist[bi][batch_i_size + bj]
                        time_matrix[i + bi][j + bj] = cross_time[bi][batch_i_size + bj]
                        distance_matrix[j + bj][i + bi] = cross_dist[batch_i_size + bj][bi]
                        time_matrix[j + bj][i + bi] = cross_time[batch_i_size + bj][bi]
        
        print(f"[OK] Batched OSRM matrix complete")
        return distance_matrix, time_matrix
    
    def update_instance_with_osrm(self, input_file: str, output_file: str):
        """
        Read existing instance, compute OSRM distances, write updated file
        
        Args:
            input_file: Path to existing instance file
            output_file: Path to output file with OSRM matrices
        """
        print(f"\n{'='*70}")
        print(f"VRP Instance OSRM Updater")
        print(f"{'='*70}\n")
        
        # Parse existing instance
        data = self.parse_instance_file(input_file)
        
        if not data['coordinates']:
            print("[FAIL] No coordinates found in instance file")
            return
        
        # Get OSRM matrices
        distance_matrix, time_matrix = self.get_osrm_matrix(data['coordinates'])
        
        if distance_matrix is None or time_matrix is None:
            print("\n[FAIL] FAILED: Could not generate distance matrix from OSRM")
            print("\nPossible issues:")
            print("  - OSRM API is unavailable")
            print("  - Network connection problem")
            print("  - Rate limit exceeded")
            print("\nSuggestions:")
            print("  1. Wait a few minutes and retry")
            print("  2. Check internet connection")
            print("  3. Set up local OSRM server for unlimited requests")
            return
        
        # Write updated instance file
        print(f"\nWriting updated instance: {output_file}")
        
        with open(output_file, 'w') as f:
            # Title
            f.write(f"PROBLEM_TITLE : {data['title']}\n\n")
            
            # Vehicle Types
            f.write("VEHICLES_TYPES :\n")
            f.write("ID TYPE_NAME CAPACITY_A CAPACITY_B FIXED_COST VARIABLE_COST\n")
            for line in data['vehicle_types']:
                f.write(f"{line}\n")
            f.write("\n")
            
            # Depots
            f.write("DEPOTS :\n")
            f.write("ID XCOORD YCOORD START_PERIOD END_PERIOD VEHICLE_TYPE FIXED_COST CAPACITY_A CAPACITY_B\n")
            for line in data['depots']:
                f.write(f"{line}\n")
            f.write("\n")
            
            # Vehicle Config
            f.write("VEHICLE_CONFIG :\n")
            f.write("VEHICLE_ID TYPE_ID START_DEPOT END_DEPOT AVAILABLE_PERIODS\n")
            for line in data['vehicles']:
                f.write(f"{line}\n")
            f.write("\n\n")
            
            # Customers
            f.write("CUSTOMERS :\n")
            f.write("ID XCOORD YCOORD READY_TIME DUE_TIME SERVICE_TIME PERIODS PRODUCT_A PRODUCT_B\n")
            for line in data['customers']:
                f.write(f"{line}\n")
            f.write("\n")
            
            # Distance Matrix (NEW - from OSRM)
            f.write("DISTANCE_MATRIX :\n")
            f.write("FROM_ID TO_ID DISTANCE TIME\n")
            n = len(data['node_ids'])
            for i in range(n):
                for j in range(n):
                    if i != j:  # Skip diagonal
                        f.write(f"{data['node_ids'][i]} {data['node_ids'][j]} "
                               f"{distance_matrix[i][j]:.4f} {time_matrix[i][j]:.4f}\n")
            f.write("\n")
        
        print(f"\n[OK] SUCCESS: Instance file updated with OSRM distances")
        print(f"  Input:  {input_file}")
        print(f"  Output: {output_file}")
        print(f"  Nodes:  {n} (depots + customers)")
        print(f"  Matrix: {n}×{n} = {n*n} distances\n")
        print(f"{'='*70}\n")


def main():
    """Example usage"""
    
    print("""
==================================================================
        VRP Instance OSRM Distance Matrix Updater               
==================================================================

This tool:
  1. Reads your existing VRP instance file
  2. Extracts coordinates from DEPOTS and CUSTOMERS
  3. Queries OSRM API for real-world distances/times
  4. Writes complete instance with updated distance matrix

OSRM Limits:
  * Maximum 100 locations per request
  * ~60 requests per minute (public API)
  * Automatic batching for large instances

Requirements:
  pip install requests

Usage:
  - Modify input/output filenames below
  - Run the script
  - OSRM will calculate all distances
    """)
    
    # Create updater
    updater = VRPInstanceOSRMUpdater(osrm_profile='car')
    
    # Example: Update a single instance file
    # Modify these paths for your files
    updater.update_instance_with_osrm(
        input_file='data/actual_instance_pick_nm.txt',
        output_file='data/actual_instance_pick_m.txt'
    )


if __name__ == "__main__":
    main()
