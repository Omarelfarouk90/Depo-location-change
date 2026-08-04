import folium
from folium.plugins import AntPath
import requests
import json
import time
import os

# ============================================================
# 1. Parse instance 16 coordinates from actual_instance16.txt
# ============================================================
def parse_instance_coordinates(filepath):
    coordinates = {}
    current_section = ""
    with open(filepath, 'r') as f:
        for line in f:
            s = line.strip()
            if not s or s.startswith("PROBLEM_TITLE"):
                continue
            
            upper = s.upper()
            if upper.startswith("VEHICLES_TYPES"):
                current_section = "VEHICLES_TYPES"
                continue
            elif upper.startswith("DEPOTS"):
                current_section = "DEPOTS"
                continue
            elif upper.startswith("VEHICLE_CONFIG"):
                current_section = "VEHICLE_CONFIG"
                continue
            elif upper.startswith("DISTANCE_MATRIX"):
                current_section = "DISTANCE_MATRIX"
                continue
            elif upper.startswith("CUSTOMERS"):
                current_section = "CUSTOMERS"
                continue
            
            parts = s.split()
            if not parts:
                continue
            
            if current_section == "DEPOTS" and not upper.startswith("ID"):
                d_id = int(parts[0])
                x = float(parts[1])
                y = float(parts[2])
                coordinates[d_id] = (x, y)  # (lon, lat)
                
            elif current_section == "CUSTOMERS" and not upper.startswith("ID"):
                c_id = int(parts[0])
                x = float(parts[1])
                y = float(parts[2])
                coordinates[c_id] = (x, y)
    
    return coordinates


# ============================================================
# 2. Load solution routes from solution_output.json
# ============================================================
def load_solution(filepath):
    with open(filepath, 'r') as f:
        data = json.load(f)
    return data['routes']


# ============================================================
# 3. Get OSRM route between two coordinates
# ============================================================
OSRM_CACHE_FILE = "osrm_route_cache.json"
osrm_cache = {}

def load_osrm_cache():
    global osrm_cache
    if os.path.exists(OSRM_CACHE_FILE):
        with open(OSRM_CACHE_FILE, 'r') as f:
            osrm_cache = json.load(f)

def save_osrm_cache():
    with open(OSRM_CACHE_FILE, 'w') as f:
        json.dump(osrm_cache, f)

def get_osrm_route(coord1, coord2, profile='driving'):
    """Get real road route between two coordinates using OSRM."""
    # coord format: (lon, lat)
    cache_key = f"{profile}-{coord1[0]:.6f},{coord1[1]:.6f};{coord2[0]:.6f},{coord2[1]:.6f}"
    
    if cache_key in osrm_cache:
        return osrm_cache[cache_key]
    
    # OSRM expects: lon,lat;lon,lat
    coord_str = f"{coord1[0]},{coord1[1]};{coord2[0]},{coord2[1]}"
    url = f"http://router.project-osrm.org/route/v1/{profile}/{coord_str}?overview=full&geometries=geojson"
    
    try:
        response = requests.get(url, timeout=15)
        if response.status_code == 200:
            data = response.json()
            if data['code'] == 'Ok' and data['routes']:
                # OSRM returns [lon, lat], folium needs [lat, lon]
                route_coords = [[lat, lon] for lon, lat in data['routes'][0]['geometry']['coordinates']]
                osrm_cache[cache_key] = route_coords
                save_osrm_cache()
                return route_coords
        else:
            print(f"OSRM request failed: {response.status_code} - {response.text}")
    except Exception as e:
        print(f"OSRM error: {e}")
    
    # Fallback: straight line
    return [[coord1[1], coord1[0]], [coord2[1], coord2[0]]]


def get_route_for_sequence(sequence, coordinates, profile='driving'):
    """Get full route geometry for a sequence of node IDs."""
    full_route = []
    for i in range(len(sequence) - 1):
        node_from = sequence[i]
        node_to = sequence[i + 1]
        
        if node_from not in coordinates or node_to not in coordinates:
            print(f"Warning: Missing coordinates for {node_from} or {node_to}")
            continue
        
        coord1 = coordinates[node_from]
        coord2 = coordinates[node_to]
        
        segment = get_osrm_route(coord1, coord2, profile)
        if segment:
            if full_route and segment:
                # Avoid duplicate connecting point
                if full_route[-1] == segment[0]:
                    full_route.extend(segment[1:])
                else:
                    full_route.extend(segment)
            else:
                full_route.extend(segment)
        
        # Small delay to respect OSRM rate limits
        time.sleep(0.15)
    
    return full_route


# ============================================================
# 4. Create folium map
# ============================================================
def create_visualization():
    # Load data
    instance_path = r"C:\Users\omohammedelsherif\VRP-Grocery-update\Depo location change\data\actual_instance16_centerpick_osrm.txt"
    solution_path = r"C:\Users\omohammedelsherif\VRP-Grocery-update\Depo location change\solution_output.json"
    output_path = r"C:\Users\omohammedelsherif\VRP-Grocery-update\Depo location change\instance16_realistic_routes_map.html"
    
    print("Loading instance coordinates...")
    coordinates = parse_instance_coordinates(instance_path)
    print(f"Loaded {len(coordinates)} nodes (depots + customers)")
    
    # Verify customer 16 exists
    if 16 in coordinates:
        print(f"Customer 16 found at: {coordinates[16]}")
    else:
        print("WARNING: Customer 16 not found in coordinates!")
    
    print("Loading solution...")
    routes = load_solution(solution_path)
    print(f"Loaded {len(routes)} routes")
    
    # Load OSRM cache
    load_osrm_cache()
    print(f"OSRM cache loaded: {len(osrm_cache)} entries")
    
    # Calculate map center (average of all coordinates)
    avg_lat = sum(c[1] for c in coordinates.values()) / len(coordinates)
    avg_lon = sum(c[0] for c in coordinates.values()) / len(coordinates)
    
    # Create map
    m = folium.Map(
        location=[avg_lat, avg_lon],
        zoom_start=13,
        tiles='cartodbpositron'
    )
    
    # Add tile layer options
    folium.TileLayer('openstreetmap', name='OpenStreetMap').add_to(m)
    folium.TileLayer('cartodbdark_matter', name='Dark Mode').add_to(m)
    
    # Route colors
    route_colors = ['red', 'blue', 'green', 'purple', 'orange', 'darkred', 'cadetblue']
    
    # ============================================================
    # Add markers for all nodes
    # ============================================================
    # Depots (0, 1)
    for depot_id in [0, 1]:
        if depot_id in coordinates:
            lon, lat = coordinates[depot_id]
            folium.Marker(
                location=[lat, lon],
                icon=folium.Icon(icon='warehouse', prefix='fa', color='green'),
                popup=f"Depot {depot_id}",
                tooltip=f"Depot {depot_id}"
            ).add_to(m)
    
    # Customers
    for cust_id, (lon, lat) in coordinates.items():
        if cust_id in [0, 1]:  # Skip depots
            continue
        
        # Special marker for customer 16
        if cust_id == 16:
            folium.Marker(
                location=[lat, lon],
                icon=folium.Icon(icon='star', prefix='fa', color='red', icon_color='white'),
                popup=f"⭐ Customer {cust_id} (HIGHLIGHTED)",
                tooltip=f"⭐ Customer {cust_id} - SPECIAL"
            ).add_to(m)
            # Add a circle marker for extra visibility
            folium.CircleMarker(
                location=[lat, lon],
                radius=12,
                color='red',
                fill=True,
                fillColor='red',
                fillOpacity=0.3,
                popup=f"Customer 16 - Highlighted"
            ).add_to(m)
        else:
            folium.CircleMarker(
                location=[lat, lon],
                radius=5,
                color='blue',
                fill=True,
                fillColor='blue',
                fillOpacity=0.7,
                popup=f"Customer {cust_id}",
                tooltip=f"Customer {cust_id}"
            ).add_to(m)
    
    # ============================================================
    # Draw routes with real OSRM roads
    # ============================================================
    for i, route in enumerate(routes):
        vehicle_id = route['vehicle_id']
        period = route['period']
        sequence = route['sequence']
        cost = route['cost']
        route_num = route['route_num']
        
        color = route_colors[i % len(route_colors)]
        
        print(f"\nProcessing Route {route_num} (Vehicle {vehicle_id}, Period {period})...")
        print(f"  Sequence: {sequence}")
        
        # Get real road route
        route_coords = get_route_for_sequence(sequence, coordinates)
        
        if route_coords:
            # Draw animated route
            AntPath(
                route_coords,
                color=color,
                weight=4,
                opacity=0.8,
                dash_array=[10, 20],
                delay=800,
                pulse_color='#FFFFFF'
            ).add_to(m)
            
            # Add route info as a polyline tooltip (static line for tooltip)
            folium.PolyLine(
                route_coords,
                color=color,
                weight=3,
                opacity=0.5,
                tooltip=f"Route {route_num} | Vehicle {vehicle_id} | Period {period} | Cost: {cost:.2f}"
            ).add_to(m)
            
            print(f"  Route drawn with {len(route_coords)} coordinate points")
        else:
            print(f"  WARNING: No route coordinates generated!")
    
    # ============================================================
    # Add legend
    # ============================================================
    legend_html = '''
    <div style="position: fixed; bottom: 50px; left: 50px; width: 300px; 
                border:2px solid grey; z-index:9999; font-size:13px;
                background-color:white; padding: 10px; border-radius: 5px;">
        <b>🗺️ Instance 16 - Real Road Routes</b><br><br>
        <i class="fa fa-warehouse" style="color:green"></i> Depot (0, 1)<br>
        <i class="fa fa-circle" style="color:blue"></i> Customer<br>
        <i class="fa fa-star" style="color:red"></i> <b>Customer 16 (Highlighted)</b><br><br>
        <b>Routes:</b><br>
    '''
    
    for i, route in enumerate(routes):
        color = route_colors[i % len(route_colors)]
        legend_html += f'&nbsp; <span style="color:{color}">■■■</span> Route {route["route_num"]}: Vehicle {route["vehicle_id"]} (Period {route["period"]}, Cost: {route["cost"]:.1f})<br>'
    
    legend_html += '''
        <br><i class="fa fa-road" style="color:gray"></i> Animated real road routes (OSRM)
    </div>
    '''
    m.get_root().html.add_child(folium.Element(legend_html))
    
    # Add layer control
    folium.LayerControl().add_to(m)
    
    # Save map
    m.save(output_path)
    print(f"\n[SUCCESS] Map saved to: {output_path}")
    print(f"   Open this file in a browser to view the interactive map.")
    
    return output_path


if __name__ == "__main__":
    create_visualization()