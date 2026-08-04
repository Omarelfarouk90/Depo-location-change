import glob
import os

def check_instance(filepath):
    print(f"=== {os.path.basename(filepath)} ===")
    with open(filepath) as f:
        lines = f.readlines()
    
    # Find sections
    customer_start = None
    dist_start = None
    for i, line in enumerate(lines):
        if "CUSTOMERS" in line:
            customer_start = i
        elif "DISTANCE_MATRIX" in line:
            dist_start = i
    
    if customer_start is None or dist_start is None:
        print("  ERROR: Could not find sections")
        print()
        return
    
    # Parse customers
    customers = {}
    for i in range(customer_start + 2, dist_start):
        if i >= len(lines):
            break
        line = lines[i].strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) < 3:
            continue
        try:
            id_val = int(parts[0])
            x = float(parts[1])
            y = float(parts[2])
            customers[id_val] = (x, y)
        except:
            continue
    
    # Find co-located customers
    seen_coords = {}
    for id_val, coord in customers.items():
        seen_coords.setdefault(coord, []).append(id_val)
    
    colocated = {coord: ids for coord, ids in seen_coords.items() if len(ids) > 1}
    if colocated:
        print(f"  CO-LOCATED ({len(colocated)} groups):")
        for coord, ids in colocated.items():
            print(f"    Coord ({coord[0]:.6f}, {coord[1]:.6f}): IDs {ids}")
    
    # Check distance matrix for duplicate pairs
    pair_count = {}
    for i in range(dist_start + 2, len(lines)):
        line = lines[i].strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) < 4:
            continue
        try:
            from_id = int(parts[0])
            to_id = int(parts[1])
            pair = (from_id, to_id)
            pair_count[pair] = pair_count.get(pair, 0) + 1
        except:
            continue
    
    has_duplicates = False
    for pair, count in sorted(pair_count.items()):
        if count > 1:
            has_duplicates = True
            print(f"  DUPLICATE: {pair} appears {count} times")
    
    # Check for missing entries between co-located customers
    missing_found = False
    if colocated:
        all_ids = sorted(customers.keys())
        expected = set()
        for from_id in all_ids:
            for to_id in all_ids:
                if from_id != to_id:
                    expected.add((from_id, to_id))
        
        actual = set(pair_count.keys())
        missing = expected - actual
        if missing:
            missing_by_from = {}
            for f, t in sorted(missing):
                missing_by_from.setdefault(f, []).append(t)
            print(f"  MISSING ENTRIES ({len(missing)} total):")
            for f in sorted(missing_by_from.keys()):
                print(f"    From {f}: missing to {sorted(missing_by_from[f])}")
            missing_found = True
    
    if not has_duplicates and not missing_found:
        print("  OK - No issues found")
    print()


# Check all instance files
files = sorted(glob.glob("data/actual_instance*.txt"))
for f in files:
    check_instance(f)
