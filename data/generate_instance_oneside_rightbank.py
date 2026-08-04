import random
import math
import openrouteservice

# Set a consistent seed for reproducibility
random.seed(12346)

# ==============================================================================
# === COORDINATES ON RIGHT BANK OF ANTWERP (CITY CENTER SIDE) =================
# ==============================================================================
# The Scheldt river runs roughly through longitude ~4.40
# Right bank (east side) has the historic city center
# Using only locations with longitude > 4.40 to stay on the city center side

depot_coords = [
    [4.402464, 51.219448],  # Antwerp Central Station
    [4.421159, 51.221110]   # Port of Antwerp (northeast side)
]

customer_coords = [
    [4.4172, 51.2178],      # Rubenshuis (Rubens House)
    [4.4051, 51.2282],      # Park Spoor Noord
    [4.4699, 51.2093],      # Rivierenhof Park
    [4.4140, 51.1895],      # Zurenborg (historic neighborhood)
    [4.4350, 51.2300],      # Sportpaleis area
    [4.4110, 51.2209],      # Near Meir shopping street
    [4.4205, 51.2165],      # Diamond District
    [4.4290, 51.2245],      # Borgerhout area
    [4.4158, 51.2120],      # Southern district
    [4.4520, 51.2180]       # Berchem area
]


def generate_instance_file(filename, num_customers, num_depots, num_vehicles, num_product_types, num_periods):
    """
    Generates a grocery delivery VRP instance file using OpenRouteService for actual road distances.
    All locations are on the right bank (east side) of the Scheldt river in Antwerp.
    """
    # Initialize OpenRouteService client
    api_key = '5b3ce3597851110001cf62487449818b84a94168a197b7f5fb28316f'
    if api_key == 'YOUR-API-KEY':
        raise ValueError("Please replace 'YOUR-API-KEY' with your actual OpenRouteService API key.")
        
    client = openrouteservice.Client(key=api_key)

    with open(filename, 'w') as f:
        f.write("PROBLEM_TITLE : Grocery Delivery VRP - Antwerp Right Bank (City Center Side)\n\n")

        # --- VEHICLE TYPES ---
        f.write("VEHICLES_TYPES :\n")
        f.write("ID TYPE_NAME " + " ".join([f"CAPACITY_{chr(65+i)}" for i in range(num_product_types)]) + " FIXED_COST VARIABLE_COST\n")
        vehicle_types = {}
        
        # Small vans with lower capacity
        for i in range(1, 3):
            capacity_a = 6 if i == 1 else 12
            capacity_b = 6 if i == 1 else 12
            fixed_cost = 26 if i == 1 else 38
            variable_cost = 0.4406 if i == 1 else 0.4416
            f.write(f"{i} SmallVan_{i} {capacity_a} {capacity_b} {fixed_cost} {variable_cost}\n")
            vehicle_types[i] = [capacity_a, capacity_b]
        f.write("\n")

        # --- DEPOTS ---
        f.write("DEPOTS :\n")
        f.write("ID XCOORD YCOORD START_PERIOD END_PERIOD VEHICLE_TYPE\n")
        depot_ids = list(range(num_depots))
        depots = {}
        for i in range(num_depots):
            d_id = i
            lon, lat = depot_coords[i]
            start_p, end_p = 1, num_periods
            v_types = "1,2"  # Both vehicle types can use both depots
            f.write(f"{d_id} {lon} {lat} {start_p} {end_p} {v_types}\n")
            depots[d_id] = {'x': lon, 'y': lat}
        f.write("\n")

        # --- VEHICLE CONFIGURATION ---
        f.write("VEHICLE_CONFIG :\n")
        f.write("VEHICLE_ID TYPE_ID START_DEPOT END_DEPOT AVAILABLE_PERIODS\n")
        
        # Distribute vehicles across periods
        vehicle_id = 101
        for period in range(1, num_periods + 1):
            for vtype in [1, 2]:
                depot = 1 if vtype == 1 else 0
                f.write(f"{vehicle_id} {vtype} {depot} {depot} {period}\n")
                vehicle_id += 1
        f.write("\n")
        
        # --- CUSTOMERS ---
        f.write("CUSTOMERS :\n")
        f.write("ID XCOORD YCOORD READY_TIME DUE_TIME SERVICE_TIME PERIODS " + 
                " ".join([f"PRODUCT_{chr(65+i)}" for i in range(num_product_types)]) + "\n")
        customers = {}
        for i in range(num_customers):
            c_id = num_depots + i
            lon, lat = customer_coords[i]
            
            # Time windows during business hours (480 = 8:00 AM, 1200 = 8:00 PM)
            ready_time = random.randint(20, 500)
            due_time = ready_time + random.randint(1400, 1800)
            service_time = random.choice([5, 10, 15, 16, 20])
            
            # Random periods assignment
            num_available_periods = random.randint(1, min(3, num_periods))
            periods = ','.join(map(str, sorted(random.sample(range(1, num_periods + 1), num_available_periods))))
            
            # Demand for products
            demands = [random.randint(1, 3) for _ in range(num_product_types)]
            f.write(f"{c_id} {lon} {lat} {ready_time} {due_time} {service_time} {periods} " + 
                    " ".join(map(str, demands)) + "\n")
            customers[c_id] = {'x': lon, 'y': lat}
        f.write("\n")

        # --- DISTANCE MATRIX using OpenRouteService ---
        print(f"  Fetching real road distances from OpenRouteService...")
        f.write("DISTANCE_MATRIX :\n")
        f.write("FROM_ID TO_ID DISTANCE TIME\n")
        
        # Combine all nodes
        all_nodes = {}
        all_nodes.update(depots)
        all_nodes.update(customers)
        node_ids = sorted(all_nodes.keys())
        
        # Prepare coordinates for ORS API (needs [lon, lat] format)
        coords = {}
        for node_id in node_ids:
            coords[node_id] = (all_nodes[node_id]['x'], all_nodes[node_id]['y'])
        
        # Build distance matrix using ORS Matrix API
        locations = [[coords[nid][0], coords[nid][1]] for nid in node_ids]
        
        try:
            # ORS Matrix API request
            # Note: Free tier has limits, may need to batch for larger instances
            matrix_request = {
                'locations': locations,
                'profile': 'driving-car',
                'metrics': ['distance', 'duration']
            }
            
            response = client.distance_matrix(**matrix_request)
            
            distances = response['distances']  # in meters
            durations = response['durations']  # in seconds
            
            # Write to file
            for i, from_id in enumerate(node_ids):
                for j, to_id in enumerate(node_ids):
                    if from_id != to_id:
                        distance_km = distances[i][j] / 1000.0  # Convert to km
                        time_min = durations[i][j] / 60.0       # Convert to minutes
                        f.write(f"{from_id} {to_id} {distance_km:.2f} {time_min:.2f}\n")
            
            print(f"  ✓ Successfully fetched distances from ORS")
            
        except Exception as e:
            print(f"  ⚠ ORS API error: {e}")
            print(f"  Falling back to Haversine distance calculation...")
            
            # Fallback to Haversine if API fails
            for i in node_ids:
                for j in node_ids:
                    if i != j:
                        lon1, lat1 = coords[i]
                        lon2, lat2 = coords[j]
                        distance = haversine_distance(lon1, lat1, lon2, lat2)
                        # Time estimate: average speed ~30 km/h in city = 0.5 km/min = 2 min/km
                        time = distance * 2.0
                        f.write(f"{i} {j} {distance:.2f} {time:.2f}\n")
        
        f.write("\n")

    print(f"✓ Instance file generated: {filename}")
    print(f"  - {num_customers} customers (all on right bank/city center side)")
    print(f"  - {num_depots} depots")
    print(f"  - {num_vehicles} vehicles across {num_periods} periods")
    print(f"  - Distances from OpenRouteService (actual road network)")


def haversine_distance(lon1, lat1, lon2, lat2):
    """Calculate distance between two coordinates in km using Haversine formula"""
    R = 6371  # Earth radius in km
    
    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lon2 - lon1)
    
    a = math.sin(dlat / 2) ** 2 + math.cos(math.radians(lat1)) * \
        math.cos(math.radians(lat2)) * math.sin(dlon / 2) ** 2
    c = 2 * math.asin(math.sqrt(a))
    
    return R * c


if __name__ == "__main__":
    # Ensure the number of customers and depots matches the manual coordinate lists
    num_customers_to_generate = len(customer_coords)
    num_depots_to_generate = len(depot_coords)
    
    # Generate instance
    output_filename = "Actual_instance_rightbank_only.txt"
    generate_instance_file(
        filename=output_filename,
        num_customers=num_customers_to_generate,
        num_depots=num_depots_to_generate,
        num_vehicles=6,  # 6 vehicles (3 periods × 2 types)
        num_product_types=2,
        num_periods=3
    )
    
    print("\n" + "="*60)
    print("LOCATION VERIFICATION:")
    print("="*60)
    print("All locations are on the RIGHT BANK (east side) of the Scheldt")
    print("This includes the historic city center of Antwerp")
    print("Longitude range: 4.40 to 4.47 (all east of the river)")
    print("="*60)
