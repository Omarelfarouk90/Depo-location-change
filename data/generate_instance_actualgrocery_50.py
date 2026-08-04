import random
import math
import openrouteservice # <-- IMPORT THE NEW LIBRARY

# Set a consistent seed for reproducibility
random.seed(1234)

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
[4.411662, 51.220871],
[4.401905, 51.216795],
[4.4095, 51.217931],
[4.409773, 51.219803],
[4.400835, 51.222664],
[4.403282, 51.221606],
[4.403896, 51.218191],
[4.405883, 51.217081],
[4.407605, 51.221927],
[4.40665, 51.222002],
[4.399735, 51.22145],
[4.400693, 51.219392],
[4.411721, 51.223571],
[4.407301, 51.22287],
[4.400876, 51.220864],
[4.406559, 51.216327],
[4.402636, 51.214445],
[4.401954, 51.220679],
[4.405077, 51.2131],
[4.401285, 51.222809],
[4.402469, 51.224148],
[4.402546, 51.224309],
[4.400892, 51.219409],
[4.40379, 51.220243],
[4.409028, 51.215009],
[4.405012, 51.226614],
[4.407426, 51.223324],
[4.40348, 51.214805],
[4.401079, 51.216956],
[4.404984, 51.219397],
[4.407568, 51.219717],
[4.402948, 51.222599],
[4.40491, 51.215692],
[4.400535, 51.221656],
[4.410709, 51.220857],
[4.41015, 51.218968],
[4.402919, 51.229096],
[4.402773, 51.220724],
[4.399944, 51.223191],
[4.400584, 51.222457],
[4.400774, 51.22654],
[4.4067, 51.220597],
[4.402825, 51.220219],
[4.407841, 51.218889],
[4.400055, 51.213129],
[4.400065, 51.221407],
[4.413556, 51.219516],
[4.401895, 51.220786],
[4.400898, 51.218264],
[4.405708, 51.220677]
# [4.403945, 51.220521],
# [4.401416, 51.221486],
# [4.407111, 51.228483],
# [4.400815, 51.226661],
# [4.400765, 51.223187],
# [4.399976, 51.221229],
# [4.403938, 51.216975],
# [4.400792, 51.228819],
# [4.40522, 51.219984],
# [4.400575, 51.220127]
# [4.404518, 51.224898],
# [4.400402, 51.220773],
# [4.40709, 51.224402],
# [4.402771, 51.22454],
# [4.400256, 51.220308],
# [4.399718, 51.221666],
# [4.401059, 51.213164],
# [4.402, 51.214],
# [4.403, 51.215],
# [4.404, 51.216],
# [4.405, 51.217],
# [4.406, 51.218],
# [4.407, 51.219],
# [4.408, 51.22],
# [4.409, 51.221],
# [4.41, 51.222],
# [4.411, 51.223],
# [4.412, 51.224],
# [4.413, 51.225],
# [4.414, 51.226],
# [4.415, 51.227],
# [4.416, 51.228],
# [4.417, 51.229],
# [4.418, 51.23],
# [4.419, 51.231],
# [4.42, 51.232],
# [4.421, 51.233],
# [4.422, 51.234],
# [4.423, 51.235],
# [4.424, 51.236],
# [4.425, 51.237],
# [4.426, 51.238],
# [4.427, 51.239],
# [4.428, 51.24],
# [4.429, 51.241],
# [4.43, 51.242],
# [4.431, 51.243],
# [4.432, 51.244],
# [4.433, 51.245],
# [4.434, 51.246],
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
        # Uses the manually defined coordinates with merged product demands
        f.write("CUSTOMERS :\n")
        f.write("ID XCOORD YCOORD READY_TIME DUE_TIME SERVICE_TIME PERIODS " + " ".join([f"PRODUCT_{chr(65+i)}" for i in range(num_product_types)]) + "\n")
        customers = {}
        for i in range(num_customers):
            c_id = num_depots + i
            lon, lat = customer_coords[i] # Get manual coordinates
            ready_time = random.randint(0, 500)
            due_time = ready_time + random.randint(1800, 2000)
            service_time = random.randint(5, 20)
            periods = random.sample(range(1, num_periods + 1), random.randint(1, num_periods))
            # Generate product demands and add them inline
            demands = [random.randint(1, 3) if j == 0 else random.randint(1, 3) for j in range(num_product_types)]
            f.write(f"{c_id} {lon} {lat} {ready_time} {due_time} {service_time} {','.join(map(str, sorted(periods)))} " + " ".join(map(str, demands)) + "\n")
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

        # Note: PRODUCTS section removed - demands now merged into CUSTOMERS section above

if __name__ == "__main__":
    # Ensure the number of customers and depots matches the manual coordinate lists
    num_customers_to_generate = len(customer_coords)
    num_depots_to_generate = len(depot_coords)
    
    generate_instance_file(
        filename="grocery_instance_50ors6.txt",
        num_customers=num_customers_to_generate,
        num_depots=num_depots_to_generate,
        num_vehicles=2,
        num_product_types=2,
        num_periods=1
    )
    print(f"\nGenerated 'grocery_instance_50ors6.txt' with {num_customers_to_generate} customers, "
          f"{num_depots_to_generate} depots, and real-world distances from ORS.")