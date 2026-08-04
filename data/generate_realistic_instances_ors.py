import random
import math
import openrouteservice

# Set seed for reproducibility
random.seed(12346)

# OpenRouteService API Key
API_KEY = '5b3ce3597851110001cf62487449818b84a94168a197b7f5fb28316f'

# Antwerp city bounds (lat, lon)
ANTWERP_BOUNDS = {
    'lat_min': 51.195,
    'lat_max': 51.250,
    'lon_min': 4.360,
    'lon_max': 4.470
}

# Fixed vehicle types matching the provided instance
VEHICLE_TYPES = {
    1: {
        'name': 'SmallVan_1',
        'capacity_a': 6,
        'capacity_b': 6,
        'fixed_cost': 26,
        'variable_cost': 0.4406
    },
    2: {
        'name': 'SmallVan_2',
        'capacity_a': 12,
        'capacity_b': 12,
        'fixed_cost': 38,
        'variable_cost': 0.4416
    }
}

# Fixed depot coordinates in Antwerp
FIXED_DEPOT_COORDS = [
    [4.402464, 51.219448],  # Antwerp Central Station
    [4.421159, 51.221110]   # Port of Antwerp
]

def generate_antwerp_coord():
    """Generate random coordinates within Antwerp city bounds"""
    lat = random.uniform(ANTWERP_BOUNDS['lat_min'], ANTWERP_BOUNDS['lat_max'])
    lon = random.uniform(ANTWERP_BOUNDS['lon_min'], ANTWERP_BOUNDS['lon_max'])
    return [lon, lat]

def get_distance_matrix_from_ors(client, locations, node_ids):
    """
    Fetch distance and time matrix from OpenRouteService API
    Returns: distances_m (in meters), durations_s (in seconds)
    """
    try:
        print(f"  Requesting distance matrix for {len(locations)} locations from ORS API...")
        matrix = client.distance_matrix(
            locations=locations,
            profile='driving-car',
            metrics=['distance', 'duration'],
            validate=False
        )
        distances_m = matrix['distances']
        durations_s = matrix['durations']
        print(f"  Successfully received distance matrix from ORS")
        return distances_m, durations_s
    except Exception as e:
        print(f"  Error fetching from ORS API: {e}")
        print(f"  Falling back to Haversine distance calculation")
        return None, None

def haversine_distance(lat1, lon1, lat2, lon2):
    """Calculate distance between two coordinates in km using Haversine formula"""
    R = 6371  # Earth radius in km
    lat1_rad = math.radians(lat1)
    lat2_rad = math.radians(lat2)
    delta_lat = math.radians(lat2 - lat1)
    delta_lon = math.radians(lon2 - lon1)
    
    a = math.sin(delta_lat/2)**2 + math.cos(lat1_rad) * math.cos(lat2_rad) * math.sin(delta_lon/2)**2
    c = 2 * math.atan2(math.sqrt(a), math.sqrt(1-a))
    return R * c

def generate_realistic_instance(client, filename, num_customers, num_periods, instance_num):
    """Generate a single realistic VRP instance using ORS data"""
    
    # Calculate vehicle allocation
    num_vehicles = max(2, (num_customers + 9) // 10)
    
    # Generate customer coordinates (unique)
    all_coords = [list(coord) for coord in FIXED_DEPOT_COORDS]  # Start with depots
    customer_coords = []
    for _ in range(num_customers):
        customer_coords.append(generate_antwerp_coord())
    all_coords.extend(customer_coords)
    
    # All node IDs: depots (0,1), then customers (2 onwards)
    node_ids = list(range(len(all_coords)))
    locations = all_coords  # [[lon, lat], ...]
    
    # Fetch distance matrix from ORS
    client_obj = client
    distances_m, durations_s = get_distance_matrix_from_ors(client_obj, locations, node_ids)
    
    # If ORS fails, use Haversine as fallback
    if distances_m is None:
        print(f"  Using Haversine fallback for distance calculation")
        distances_m = []
        durations_s = []
        for i in range(len(all_coords)):
            row_dist = []
            row_dur = []
            for j in range(len(all_coords)):
                if i == j:
                    row_dist.append(0)
                    row_dur.append(0)
                else:
                    lon1, lat1 = all_coords[i]
                    lon2, lat2 = all_coords[j]
                    dist_km = haversine_distance(lat1, lon1, lat2, lon2)
                    dist_m = dist_km * 1000
                    time_s = dist_m / (50 / 3.6)  # Assuming 50 km/h average speed
                    row_dist.append(dist_m)
                    row_dur.append(time_s)
            distances_m.append(row_dist)
            durations_s.append(row_dur)
    
    # Calculate balanced demand
    total_capacity_a = sum(vtype['capacity_a'] for vtype in VEHICLE_TYPES.values()) * num_vehicles
    total_capacity_b = sum(vtype['capacity_b'] for vtype in VEHICLE_TYPES.values()) * num_vehicles
    max_demand_a = max(1, total_capacity_a // (num_customers + 1))
    max_demand_b = max(1, total_capacity_b // (num_customers + 1))
    
    with open(filename, 'w') as f:
        f.write(f"PROBLEM_TITLE : Realistic Grocery Delivery VRP - Instance {instance_num}\n\n")
        
        # Vehicle types
        f.write("VEHICLES_TYPES :\n")
        f.write("ID TYPE_NAME CAPACITY_A CAPACITY_B FIXED_COST VARIABLE_COST\n")
        for vtype_id, vtype in VEHICLE_TYPES.items():
            f.write(f"{vtype_id} {vtype['name']} {vtype['capacity_a']} {vtype['capacity_b']} {vtype['fixed_cost']} {vtype['variable_cost']}\n")
        f.write("\n")
        
        # Depots
        f.write("DEPOTS :\n")
        f.write("ID XCOORD YCOORD START_PERIOD END_PERIOD VEHICLE_TYPE\n")
        for depot_id in range(2):  # 2 fixed depots
            lon, lat = FIXED_DEPOT_COORDS[depot_id]
            f.write(f"{depot_id} {lon} {lat} 1 {num_periods} 1\n")
        f.write("\n")
        
        # Vehicle configuration
        f.write("VEHICLE_CONFIG :\n")
        f.write("VEHICLE_ID TYPE_ID START_DEPOT END_DEPOT AVAILABLE_PERIODS\n")
        for v_idx in range(num_vehicles):
            vehicle_id = 101 + v_idx
            type_id = 1 if v_idx % 2 == 0 else 2
            depot_id = v_idx % 2
            periods = ",".join(map(str, range(1, num_periods + 1)))
            f.write(f"{vehicle_id} {type_id} {depot_id} {depot_id} {periods}\n")
        f.write("\n")
        
        # Customers
        f.write("CUSTOMERS :\n")
        f.write("ID XCOORD YCOORD READY_TIME DUE_TIME SERVICE_TIME PERIODS PRODUCT_A PRODUCT_B\n")
        for cust_idx, (lon, lat) in enumerate(customer_coords):
            customer_id = 2 + cust_idx
            # Time windows: 480-1000 min ready time, 1800-4800 min due time offset
            ready_time = random.randint(480, 1000)
            due_time = ready_time + random.randint(1800, 4800)
            service_time = random.randint(1, 10)
            periods = random.randint(1, num_periods)
            demand_a = random.randint(1, max_demand_a)
            demand_b = random.randint(1, max_demand_b)
            f.write(f"{customer_id} {lon} {lat} {ready_time} {due_time} {service_time} {periods} {demand_a} {demand_b}\n")
        f.write("\n")
        
        # Distance matrix (converted to km and minutes)
        f.write("DISTANCE_MATRIX :\n")
        f.write("FROM_ID TO_ID DISTANCE TIME\n")
        for i in range(len(node_ids)):
            for j in range(len(node_ids)):
                if i != j:
                    dist_km = distances_m[i][j] / 1000.0
                    time_min = durations_s[i][j] / 60.0
                    f.write(f"{i} {j} {dist_km:.4f} {time_min:.4f}\n")
        f.write("\n")

def generate_all_instances_with_ors():
    """Generate all 20 instances using ORS API for distances"""
    
    # Initialize ORS client
    try:
        client = openrouteservice.Client(key=API_KEY)
        print("OpenRouteService client initialized successfully\n")
    except Exception as e:
        print(f"Error initializing ORS client: {e}")
        print("Please check your API key")
        return
    
    # Configuration for 20 instances
    configs = [
        # 10 customers: instances 1-6
        (10, 1, 1), (10, 1, 2), (10, 2, 3),
        (10, 2, 4), (10, 3, 5), (10, 3, 6),
        # 20 customers: instances 7-13
        (20, 1, 7), (20, 1, 8), (20, 2, 9),
        (20, 2, 10), (20, 3, 11), (20, 3, 12), (20, 3, 13),
        # 30 customers: instances 14-20
        (30, 1, 14), (30, 1, 15), (30, 2, 16),
        (30, 2, 17), (30, 3, 18), (30, 3, 19), (30, 3, 20),
    ]
    
    for num_customers, num_periods, instance_num in configs:
        filename = f"actual_instance{instance_num}.txt"
        print(f"Generating {filename}: {num_customers} customers, {num_periods} period(s)")
        
        try:
            generate_realistic_instance(
                client=client,
                filename=filename,
                num_customers=num_customers,
                num_periods=num_periods,
                instance_num=instance_num
            )
            print(f"✓ Generated {filename}\n")
        except Exception as e:
            print(f"✗ Error generating {filename}: {e}\n")
    
    print("All 20 instances generated successfully!")

if __name__ == "__main__":
    generate_all_instances_with_ors()
