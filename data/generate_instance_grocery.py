
import random
import math

random.seed(12346)
def generate_instance_file(filename, num_customers, num_depots, num_vehicles, num_product_types, num_periods):
    """
    Generates a sample grocery delivery VRP instance file.
    
    Args:
        filename (str): The name of the output file.
        num_customers (int): Number of customers.
        num_depots (int): Number of depots.
        num_vehicles (int): Number of vehicles.
        num_product_types (int): Number of different product types.
        num_periods (int): Number of planning periods.
    """
    with open(filename, 'w') as f:
        f.write("PROBLEM_TITLE : Generated Grocery Delivery VRP\n\n")

        # --- VEHICLE TYPES (MODIFIED SECTION) ---
        f.write("VEHICLES_TYPES :\n")
        # Added FIXED_COST and VARIABLE_COST to the header
        f.write("ID TYPE_NAME " + " ".join([f"CAPACITY_{chr(65+i)}" for i in range(num_product_types)]) + " FIXED_COST VARIABLE_COST\n")
        vehicle_types = {}
        for i in range(1, 3):
            capacity_vec = [random.randint(40, 40) if j == 0 else random.randint(50, 50) for j in range(num_product_types)]
            # Generate costs for small vans
            fixed_cost = random.randint(50, 80)      # Lower fixed cost
            variable_cost = round(random.uniform(1.5, 2.5), 2) # Higher variable cost per distance unit
            f.write(f"{i} SmallVan_{i} " + " ".join(map(str, capacity_vec)) + f" {fixed_cost} {variable_cost}\n")
            vehicle_types[i] = capacity_vec
        for i in range(3, 5):
            capacity_vec = [random.randint(60, 60) if j == 0 else random.randint(90, 90) for j in range(num_product_types)]
            # Generate costs for large vans
            fixed_cost = random.randint(100, 150) # Higher fixed cost
            variable_cost = round(random.uniform(0.8, 1.4), 2) # Lower variable cost per distance unit
            f.write(f"{i} LargeVan_{i} " + " ".join(map(str, capacity_vec)) + f" {fixed_cost} {variable_cost}\n")
            vehicle_types[i] = capacity_vec
        f.write("\n")

        # --- DEPOTS ---
        f.write("DEPOTS :\n")
        f.write("ID XCOORD YCOORD START_PERIOD END_PERIOD VEHICLE_TYPE\n")
        depot_ids = list(range(num_depots))
        depots = {}
        for i in range(num_depots):
            d_id = i
            x, y = random.randint(0, 100), random.randint(0, 100)
            start_p = 1
            end_p = num_periods
            v_types = random.sample(list(vehicle_types.keys()), random.randint(1, len(vehicle_types)))
            f.write(f"{d_id} {x} {y} {start_p} {end_p} {','.join(map(str, sorted(v_types)))}\n")
            depots[d_id] = {'x': x, 'y': y}
        f.write("\n")

        # --- VEHICLE CONFIGURATION ---
        f.write("VEHICLE_CONFIG :\n")
        f.write("VEHICLE_ID TYPE_ID START_DEPOT END_DEPOT AVAILABLE_PERIODS\n")
        for i in range(num_vehicles):
            v_id = 101 + i
            type_id = random.choice(list(vehicle_types.keys()))
            depot = random.choice(depot_ids)
            periods = random.sample(range(1, num_periods + 1), random.randint(1, num_periods))
            f.write(f"{v_id} {type_id} {depot} {depot} {','.join(map(str, sorted(periods)))}\n")
        f.write("\n")

        # --- CUSTOMERS ---
        f.write("CUSTOMERS :\n")
        f.write("ID XCOORD YCOORD READY_TIME DUE_TIME SERVICE_TIME PERIODS " + " ".join([f"PRODUCT_{chr(65+i)}" for i in range(num_product_types)]) + "\n")
        customers = {}
        for i in range(num_customers):
            c_id = num_depots + i
            x, y = random.randint(0, 100), random.randint(0, 100)
            ready_time = random.randint(0, 500)
            due_time = ready_time + random.randint(1800, 2000)
            service_time = random.randint(5, 20)
            periods = random.sample(range(1, num_periods + 1), random.randint(1, num_periods))
            # Generate product demands and add them inline
            demands = [random.randint(1, 3) if j == 0 else random.randint(1, 3) for j in range(num_product_types)]
            f.write(f"{c_id} {x} {y} {ready_time} {due_time} {service_time} {','.join(map(str, sorted(periods)))} " + " ".join(map(str, demands)) + "\n")
            customers[c_id] = {'x': x, 'y': y}
        f.write("\n")

        # --- DISTANCE MATRIX ---
        f.write("DISTANCE_MATRIX :\n")
        f.write("FROM_ID TO_ID DISTANCE TIME\n")
        all_nodes = {**depots, **customers}
        node_ids = sorted(all_nodes.keys())
        for i in node_ids:
            for j in node_ids:
                if i != j:
                    x1, y1 = all_nodes[i]['x'], all_nodes[i]['y']
                    x2, y2 = all_nodes[j]['x'], all_nodes[j]['y']
                    dist = math.hypot(x1 - x2, y1 - y2)
                    time = dist * 1.5 # Simple time = dist * speed factor
                    f.write(f"{i} {j} {dist:.2f} {time:.2f}\n")
        f.write("\n")

        # Note: PRODUCTS section removed - demands now merged into CUSTOMERS section above

if __name__ == "__main__":
    generate_instance_file(
        filename="grocery9_instance10.txt",
        num_customers=10,
        num_depots=1,
        num_vehicles=2,
        num_product_types=2,
        num_periods=1
    )
    print("Generated 'grocery9_instance10.txt' with 10 customers, 1 depots, 2 vehicles, 2 product types, and 1 periods.")