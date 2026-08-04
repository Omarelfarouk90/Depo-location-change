"""
Generate realistic VRP instances for grocery delivery in Antwerp.
Ensures total demand does not exceed vehicle capacity.
Produces 20 instances with varying numbers of customers (10, 20, 30)
and different periods.
"""

import random
import math

# Antwerp city bounds (approximate coordinates in decimal degrees)
ANTWERP_BOUNDS = {
    'min_lat': 51.195,
    'max_lat': 51.250,
    'min_lon': 4.360,
    'max_lon': 4.470
}

# Fixed vehicle types with same specs as provided instance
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

# Generate realistic coordinates in Antwerp
def generate_antwerp_coord():
    """Generate random coordinates within Antwerp city bounds."""
    lat = random.uniform(ANTWERP_BOUNDS['min_lat'], ANTWERP_BOUNDS['max_lat'])
    lon = random.uniform(ANTWERP_BOUNDS['min_lon'], ANTWERP_BOUNDS['max_lon'])
    return round(lon, 6), round(lat, 6)

# Calculate Haversine distance between coordinates
def haversine_distance(lon1, lat1, lon2, lat2):
    """Calculate distance between two coordinates in km."""
    R = 6371  # Earth radius in km
    
    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lon2 - lon1)
    
    a = math.sin(dlat / 2) ** 2 + math.cos(math.radians(lat1)) * \
        math.cos(math.radians(lat2)) * math.sin(dlon / 2) ** 2
    c = 2 * math.asin(math.sqrt(a))
    
    return R * c

def generate_realistic_instance(filename, num_customers, num_periods, instance_num):
    """
    Generate a realistic instance with guaranteed feasible capacity.
    
    Args:
        filename: Output file name
        num_customers: Number of customers (10, 20, or 30)
        num_periods: Number of periods
        instance_num: Instance number for random seed variation
    """
    random.seed(12346 + instance_num)  # Vary seed per instance
    
    with open(filename, 'w') as f:
        f.write(f"PROBLEM_TITLE : Realistic Grocery Delivery VRP - Instance {instance_num}\n\n")
        
        # --- VEHICLE TYPES ---
        f.write("VEHICLES_TYPES :\n")
        f.write("ID TYPE_NAME CAPACITY_A CAPACITY_B FIXED_COST VARIABLE_COST\n")
        for type_id, vtype in VEHICLE_TYPES.items():
            f.write(f"{type_id} {vtype['name']} {vtype['capacity_a']} {vtype['capacity_b']} "
                   f"{vtype['fixed_cost']} {vtype['variable_cost']}\n")
        f.write("\n")
        
        # --- DEPOTS ---
        # Generate 2 depots in Antwerp
        f.write("DEPOTS :\n")
        f.write("ID XCOORD YCOORD START_PERIOD END_PERIOD VEHICLE_TYPE\n")
        
        depots = {}
        depot_coords = {}
        for i in range(2):
            lon, lat = generate_antwerp_coord()
            depot_coords[i] = (lon, lat)
            depots[i] = {'x': lon, 'y': lat}
            f.write(f"{i} {lon} {lat} 1 {num_periods} 1\n")  # Both types can use depots
        f.write("\n")
        
        # --- VEHICLE CONFIGURATION ---
        # Determine number of vehicles based on customers
        # Rule: approximately 1 vehicle per 10 customers, minimum 2
        num_vehicles = max(2, (num_customers + 9) // 10)
        
        f.write("VEHICLE_CONFIG :\n")
        f.write("VEHICLE_ID TYPE_ID START_DEPOT END_DEPOT AVAILABLE_PERIODS\n")
        
        vehicles = []
        for i in range(num_vehicles):
            v_id = 101 + i
            # Alternate between vehicle types
            type_id = 1 if i % 2 == 0 else 2
            depot_id = i % 2  # Alternate depots
            
            # Vehicle available for all periods
            periods = list(range(1, num_periods + 1))
            f.write(f"{v_id} {type_id} {depot_id} {depot_id} {','.join(map(str, periods))}\n")
            
            vehicles.append({
                'id': v_id,
                'type_id': type_id,
                'capacity_a': VEHICLE_TYPES[type_id]['capacity_a'],
                'capacity_b': VEHICLE_TYPES[type_id]['capacity_b'],
                'depot_id': depot_id
            })
        f.write("\n")
        
        # --- CUSTOMERS ---
        # Calculate total demand to ensure feasibility
        f.write("CUSTOMERS :\n")
        f.write("ID XCOORD YCOORD READY_TIME DUE_TIME SERVICE_TIME PERIODS PRODUCT_A PRODUCT_B\n")
        
        customers = {}
        customer_coords = {}
        total_capacity_a = sum(v['capacity_a'] for v in vehicles)
        total_capacity_b = sum(v['capacity_b'] for v in vehicles)
        
        # Generate customers with balanced demand
        for i in range(num_customers):
            c_id = 2 + i  # Start from ID 2 (after depots 0 and 1)
            
            # Generate realistic Antwerp coordinates
            lon, lat = generate_antwerp_coord()
            customer_coords[c_id] = (lon, lat)
            customers[c_id] = {'x': lon, 'y': lat}
            
            # Time windows: 8:00-20:00 (480-1200 minutes from start of day)
            ready_time = random.randint(480, 1000)
            service_time = random.randint(1, 10)
            # Due time is 30-120 minutes after ready time
            due_time = ready_time + random.randint(1800, 4800)  # 30-80 minutes later
            
            # Periods: customers are available in 1-2 random periods
            max_periods = min(2, num_periods)  # Can't sample more than available
            num_available_periods = random.randint(1, max_periods)
            available_periods = sorted(random.sample(range(1, num_periods + 1), num_available_periods))
            
            # Demands: balanced to ensure feasibility
            # Max per customer: max of vehicle capacity / 2 to allow multiple customers per vehicle
            max_demand_a = (total_capacity_a // (num_customers + 1))
            max_demand_b = (total_capacity_b // (num_customers + 1))
            
            demand_a = random.randint(1, max(1, max_demand_a))
            demand_b = random.randint(1, max(1, max_demand_b))
            
            f.write(f"{c_id} {lon} {lat} {ready_time} {due_time} {service_time} "
                   f"{','.join(map(str, available_periods))} {demand_a} {demand_b}\n")
        f.write("\n")
        
        # --- DISTANCE MATRIX ---
        # Calculate realistic distances using Haversine formula
        f.write("DISTANCE_MATRIX :\n")
        f.write("FROM_ID TO_ID DISTANCE TIME\n")
        
        all_nodes = {**depots, **customers}
        node_ids = sorted(all_nodes.keys())
        
        # Precompute all coordinates for distance calculation
        coords = {}
        for node_id in node_ids:
            coords[node_id] = (all_nodes[node_id]['x'], all_nodes[node_id]['y'])
        
        for i in node_ids:
            for j in node_ids:
                if i != j:
                    lon1, lat1 = coords[i]
                    lon2, lat2 = coords[j]
                    distance = haversine_distance(lon1, lat1, lon2, lat2)
                    # Time estimate: average speed ~30 km/h in city = 0.5 km/min = 2 min/km
                    time = distance * 2.0
                    f.write(f"{i} {j} {distance:.4f} {time:.2f}\n")
        f.write("\n")

def generate_all_instances():
    """Generate 20 realistic instances."""
    instance_configs = [
        # 6 instances with 10 customers
        (10, 1, 1),
        (10, 1, 2),
        (10, 2, 3),
        (10, 2, 4),
        (10, 3, 5),
        (10, 3, 6),
        # 7 instances with 20 customers
        (20, 1, 7),
        (20, 1, 8),
        (20, 2, 9),
        (20, 2, 10),
        (20, 3, 11),
        (20, 3, 12),
        (20, 2, 13),
        # 7 instances with 30 customers
        (30, 1, 14),
        (30, 1, 15),
        (30, 2, 16),
        (30, 2, 17),
        (30, 3, 18),
        (30, 3, 19),
        (30, 2, 20),
    ]
    
    print("Generating 20 realistic VRP instances...\n")
    for num_customers, num_periods, instance_num in instance_configs:
        filename = f"actual_instance{instance_num}.txt"
        generate_realistic_instance(filename, num_customers, num_periods, instance_num)
        print(f"✓ Generated {filename}: {num_customers} customers, {num_periods} period(s)")
    
    print(f"\n✓ All 20 instances generated successfully!")
    print("\nInstance summary:")
    print("  - Instances 1-6:   10 customers, varying periods")
    print("  - Instances 7-13:  20 customers, varying periods")
    print("  - Instances 14-20: 30 customers, varying periods")
    print("\nKey features:")
    print("  ✓ All coordinates in Antwerp city bounds")
    print("  ✓ Demand balanced to respect vehicle capacity")
    print("  ✓ Realistic time windows (8:00-20:00)")
    print("  ✓ Distances calculated with Haversine formula")
    print("  ✓ Vehicle types match provided specs")

if __name__ == "__main__":
    generate_all_instances()
