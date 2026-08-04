import random
import math
import openrouteservice # <-- IMPORT THE NEW LIBRARY

# Set a consistent seed for reproducibility
random.seed(12346)

# ==============================================================================
# === 1. MANUALLY DEFINE YOUR COORDINATES HERE =================================
# ==============================================================================
# Format is [longitude, latitude] for each location.
# I've added some sample coordinates for Antwerp, Belgium.

depot_coords = [
    [4.402464, 51.219448], # Antwerp Central Station
    [4.421159, 51.221110]  # Port of Antwerp
]

customer_coords = [
    [4.3995, 51.2154],   # Grote Markt
    [4.4172, 51.2178],   # Rubenshuis
    [4.3837, 51.2211],   # Museum aan de Stroom (MAS)
    [4.4051, 51.2282],   # Park Spoor Noord
    [4.4699, 51.2093],   # Rivierenhof Park
    [4.3980, 51.2066],   # Plantin-Moretus Museum
    [4.4140, 51.1895],   # Zurenborg
    [4.3850, 51.2250],   # Red Star Line Museum
    [4.4350, 51.2300],   # Sportpaleis
    [4.3700, 51.2100]    # Left Bank (Linkeroever)
]


def generate_instance_file(filename, num_customers, num_depots, num_vehicles, num_product_types, num_periods):
    """
    Generates a sample grocery delivery VRP instance file using OpenRouteService for distances.
    """
    # ==============================================================================
    # === 2. INITIALIZE THE OPENROUTESERVICE CLIENT ================================
    # ==============================================================================
    # Make sure to replace 'YOUR-API-KEY' with your actual key!
    api_key = '5b3ce3597851110001cf62487449818b84a94168a197b7f5fb28316f'
    if api_key == 'YOUR-API-KEY':
        raise ValueError("Please replace 'YOUR-API-KEY' with your actual OpenRouteService API key.")
        
    client = openrouteservice.Client(key=api_key)

    with open(filename, 'w') as f:
        f.write("PROBLEM_TITLE : Generated Grocery Delivery VRP with ORS Distances\n\n")

        # --- VEHICLE TYPES --- (This section remains unchanged)
        f.write("VEHICLES_TYPES :\n")
        f.write("ID TYPE_NAME " + " ".join([f"CAPACITY_{chr(65+i)}" for i in range(num_product_types)]) + " FIXED_COST VARIABLE_COST\n")
        vehicle_types = {}
        for i in range(1, 3):
            capacity_vec = [random.randint(40, 40) if j == 0 else random.randint(50, 50) for j in range(num_product_types)]
            fixed_cost = random.randint(50, 80)
            variable_cost = round(random.uniform(1.5, 2.5), 2)
            f.write(f"{i} SmallVan_{i} " + " ".join(map(str, capacity_vec)) + f" {fixed_cost} {variable_cost}\n")
            vehicle_types[i] = capacity_vec
        for i in range(3, 5):
            capacity_vec = [random.randint(60, 60) if j == 0 else random.randint(90, 90) for j in range(num_product_types)]
            fixed_cost = random.randint(100, 150)
            variable_cost = round(random.uniform(0.8, 1.4), 2)
            f.write(f"{i} LargeVan_{i} " + " ".join(map(str, capacity_vec)) + f" {fixed_cost} {variable_cost}\n")
            vehicle_types[i] = capacity_vec
        f.write("\n")

        # --- DEPOTS (MODIFIED SECTION) ---
        # Uses the manually defined coordinates
        f.write("DEPOTS :\n")
        f.write("ID XCOORD YCOORD START_PERIOD END_PERIOD VEHICLE_TYPE\n")
        depot_ids = list(range(num_depots))
        depots = {}
        for i in range(num_depots):
            d_id = i
            lon, lat = depot_coords[i] # Get manual coordinates
            start_p, end_p = 1, num_periods
            v_types = random.sample(list(vehicle_types.keys()), random.randint(1, len(vehicle_types)))
            f.write(f"{d_id} {lon} {lat} {start_p} {end_p} {','.join(map(str, sorted(v_types)))}\n")
            depots[d_id] = {'x': lon, 'y': lat} # Store lon/lat for API call
        f.write("\n")

        # --- VEHICLE CONFIGURATION --- (This section remains unchanged)
        f.write("VEHICLE_CONFIG :\n")
        f.write("VEHICLE_ID TYPE_ID START_DEPOT END_DEPOT AVAILABLE_PERIODS\n")
        for i in range(num_vehicles):
            v_id = 101 + i
            type_id = random.choice(list(vehicle_types.keys()))
            depot = random.choice(depot_ids)
            periods = random.sample(range(1, num_periods + 1), random.randint(1, num_periods))
            f.write(f"{v_id} {type_id} {depot} {depot} {','.join(map(str, sorted(periods)))}\n")
        f.write("\n")
        
        # --- CUSTOMERS (MODIFIED SECTION) ---
        # Uses the manually defined coordinates
        f.write("CUSTOMERS :\n")
        f.write("ID XCOORD YCOORD READY_TIME DUE_TIME SERVICE_TIME PERIODS " + 
                " ".join([f"PRODUCT_{chr(65+i)}" for i in range(num_product_types)]) + "\n")
        customers = {}
        for i in range(num_customers):
            c_id = num_depots + i
            lon, lat = customer_coords[i] # Get manual coordinates
            ready_time = random.randint(0, 500)
            due_time = ready_time + random.randint(1800, 2000)
            service_time = random.randint(5, 20)
            periods = random.sample(range(1, num_periods + 1), random.randint(1, num_periods))
            # Generate product demands
            demands = [random.randint(1, 3) if j == 0 else random.randint(1, 3) for j in range(num_product_types)]
            f.write(f"{c_id} {lon} {lat} {ready_time} {due_time} {service_time} {','.join(map(str, sorted(periods)))} " +
                    " ".join(map(str, demands)) + "\n")
            customers[c_id] = {'x': lon, 'y': lat} # Store lon/lat for API call
        f.write("\n")

        # ==============================================================================
        # === 3. FETCH DISTANCE/TIME MATRIX FROM OPENROUTESERVICE API ================
        # ==============================================================================
        all_nodes = {**depots, **customers}
        node_ids = sorted(all_nodes.keys())
        # Prepare coordinates in the format ORS expects: [[lon1, lat1], [lon2, lat2], ...]
        locations = [[all_nodes[nid]['x'], all_nodes[nid]['y']] for nid in node_ids]

        print("Requesting distance matrix from OpenRouteService API...")
        try:
            # Call the matrix endpoint for a car profile
            matrix = client.distance_matrix(
                locations=locations,
                profile='driving-car',
                metrics=['distance', 'duration'],
                validate=False, # Request both distance (meters) and duration (seconds)
            )
            print("Successfully received matrix.")
            
            distances_m = matrix['distances'] # Distances in meters
            durations_s = matrix['durations'] # Durations in seconds

            # --- DISTANCE MATRIX (MODIFIED SECTION) ---
            # Writes the data received from the API
            f.write("DISTANCE_MATRIX :\n")
            f.write("FROM_ID TO_ID DISTANCE TIME\n")
            
            for i_idx, from_id in enumerate(node_ids):
                for j_idx, to_id in enumerate(node_ids):
                    if from_id != to_id:
                        # Get distance in kilometers and time in minutes for readability
                        dist_km = distances_m[i_idx][j_idx] / 1000.0
                        time_min = durations_s[i_idx][j_idx] / 60.0
                        #dist_km = distances_m[i_idx][j_idx] 
                        #time_min = durations_s[i_idx][j_idx]
                        
                        # Write to file (you can use km/min or meters/seconds)
                        f.write(f"{from_id} {to_id} {dist_km:.2f} {time_min:.2f}\n")
            f.write("\n")

        except Exception as e:
            print(f"An error occurred with the OpenRouteService API: {e}")
            print("Writing empty distance matrix. Please check your API key and network connection.")
            f.write("DISTANCE_MATRIX :\n")
            f.write("FROM_ID TO_ID DISTANCE TIME\n")
            f.write("\n")

if __name__ == "__main__":
    # Ensure the number of customers and depots matches the manual coordinate lists
    num_customers_to_generate = len(customer_coords)
    num_depots_to_generate = len(depot_coords)
    
    generate_instance_file(
        filename="grocery_instance_ors30.txt",
        num_customers=num_customers_to_generate,
        num_depots=num_depots_to_generate,
        num_vehicles=2,
        num_product_types=2,
        num_periods=3
    )
    print(f"\nGenerated 'grocery_instance_ors8.txt' with {num_customers_to_generate} customers, "
          f"{num_depots_to_generate} depots, and real-world distances from ORS.")