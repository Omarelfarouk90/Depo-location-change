import os
import glob
from collections import defaultdict

DATA_DIR = r"C:\Users\omohammedelsherif\VRP-Grocery-update\Depo location change\data"

def parse_instance(filepath):
    with open(filepath, 'r') as f:
        lines = f.readlines()

    depots = []
    customers = []
    distances = []
    section = None
    node_coords = {}

    for line in lines:
        ls = line.strip()
        if not ls:
            continue

        if 'DEPOTS :' in ls:
            section = 'depots_header'
            continue
        elif 'VEHICLE_CONFIG' in ls:
            section = None
            continue
        elif 'CUSTOMERS :' in ls:
            section = 'customers_header'
            continue
        elif 'DISTANCE_MATRIX :' in ls:
            section = 'dist_header'
            continue

        if ls.startswith('PROBLEM_TITLE') or ls.startswith('VEHICLES_TYPES') or ls.startswith('ID '):
            continue

        if section == 'depots_header':
            parts = ls.split()
            if len(parts) >= 4 and parts[0].isdigit():
                did = int(parts[0])
                depots.append(did)
                node_coords[did] = (parts[1], parts[2])
                section = 'depots'
            continue

        if section == 'depots':
            parts = ls.split()
            if len(parts) >= 4 and parts[0].isdigit():
                did = int(parts[0])
                depots.append(did)
                node_coords[did] = (parts[1], parts[2])
            continue

        if section == 'customers_header':
            parts = ls.split()
            if len(parts) >= 4 and parts[0].isdigit():
                cid = int(parts[0])
                customers.append(cid)
                node_coords[cid] = (parts[1], parts[2])
                section = 'customers'
            continue

        if section == 'customers':
            parts = ls.split()
            if len(parts) >= 4 and parts[0].isdigit():
                cid = int(parts[0])
                customers.append(cid)
                node_coords[cid] = (parts[1], parts[2])
            continue

        if section == 'dist_header':
            section = 'dist'
            parts = ls.split()
            if len(parts) >= 4 and parts[0].isdigit():
                distances.append((int(parts[0]), int(parts[1]), float(parts[2]), float(parts[3])))
            continue

        if section == 'dist':
            parts = ls.split()
            if len(parts) >= 4 and parts[0].isdigit():
                distances.append((int(parts[0]), int(parts[1]), float(parts[2]), float(parts[3])))

    return depots, customers, node_coords, distances


def analyze_file(filepath):
    depots, customers, node_coords, distances = parse_instance(filepath)
    n = len(depots) + len(customers)
    expected_entries = n * (n - 1)

    pair_set = set()
    duplicates = []
    for from_id, to_id, dist, time in distances:
        pair = (from_id, to_id)
        if pair in pair_set:
            duplicates.append(pair)
        pair_set.add(pair)

    all_ids = set(depots + customers)
    missing = []
    for i in all_ids:
        for j in all_ids:
            if i != j and (i, j) not in pair_set:
                missing.append((i, j))

    zero_entries = []
    zero_dist_zero_time = []
    for from_id, to_id, dist, time in distances:
        if from_id != to_id:
            if dist == 0.0 and time == 0.0:
                zero_dist_zero_time.append((from_id, to_id, dist, time))
            elif dist == 0.0:
                zero_entries.append((from_id, to_id, dist, time, "dist=0"))
            elif time == 0.0:
                zero_entries.append((from_id, to_id, dist, time, "time=0"))

    coord_to_ids = defaultdict(list)
    for nid, coord in node_coords.items():
        coord_to_ids[coord].append(nid)

    colocated_groups = {k: v for k, v in coord_to_ids.items() if len(v) > 1}

    return {
        'filename': os.path.basename(filepath),
        'n_depots': len(depots),
        'n_customers': len(customers),
        'n_total': n,
        'expected_entries': expected_entries,
        'actual_entries': len(distances),
        'missing': missing,
        'duplicates': duplicates,
        'zero_dist_zero_time': zero_dist_zero_time,
        'zero_other': zero_entries,
        'colocated_groups': colocated_groups,
        'depot_ids': sorted(depots),
        'customer_ids': sorted(customers),
    }


files = sorted(glob.glob(os.path.join(DATA_DIR, "actual_instance*.txt")))
files = [f for f in files if os.path.basename(f).replace('actual_instance','').replace('.txt','').isdigit()]
files = sorted(files, key=lambda f: int(os.path.basename(f).replace('actual_instance','').replace('.txt','')))
files = [f for f in files if 1 <= int(os.path.basename(f).replace('actual_instance','').replace('.txt','')) <= 22]

header = "{:<20} {:>6} {:>6} {:>6} {:>9} {:>7} {:>6} {:>8} {:>4} {:>6} {:>6} {:>6}".format(
    "Instance", "Depots", "Cust", "Total", "Expected", "Actual", "Match", "Missing", "Dup", "0d/0t", "0-val", "CoLoc")
print(header)
print("-" * 110)

summary = []
for fp in files:
    r = analyze_file(fp)
    match = "YES" if r['expected_entries'] == r['actual_entries'] else "NO"
    coloc_count = sum(len(v) for v in r['colocated_groups'].values())
    row = "{:<20} {:>6} {:>6} {:>6} {:>9} {:>7} {:>6} {:>8} {:>4} {:>6} {:>6} {:>6}".format(
        r['filename'], r['n_depots'], r['n_customers'], r['n_total'],
        r['expected_entries'], r['actual_entries'], match,
        len(r['missing']), len(r['duplicates']),
        len(r['zero_dist_zero_time']), len(r['zero_other']), coloc_count)
    print(row)
    summary.append(r)

print("\n\n=== DETAILED FINDINGS ===\n")

for r in summary:
    issues = []
    if r['missing']:
        preview = str(r['missing'][:20])
        if len(r['missing']) > 20:
            preview += "..."
        issues.append("  MISSING pairs ({}): {}".format(len(r['missing']), preview))
    if r['duplicates']:
        preview = str(r['duplicates'][:20])
        if len(r['duplicates']) > 20:
            preview += "..."
        issues.append("  DUPLICATE pairs ({}): {}".format(len(r['duplicates']), preview))
    if r['zero_dist_zero_time']:
        pairs_list = [(x[0],x[1]) for x in r['zero_dist_zero_time'][:30]]
        preview = str(pairs_list)
        if len(r['zero_dist_zero_time']) > 30:
            preview += "..."
        issues.append("  ZERO dist&time entries ({}): {}".format(len(r['zero_dist_zero_time']), preview))
    if r['zero_other']:
        pairs_list = [(x[0],x[1],x[4]) for x in r['zero_other'][:20]]
        preview = str(pairs_list)
        if len(r['zero_other']) > 20:
            preview += "..."
        issues.append("  ZERO-valued entries ({}): {}".format(len(r['zero_other']), preview))
    if r['colocated_groups']:
        for coord, ids in r['colocated_groups'].items():
            issues.append("  CO-LOCATED nodes: {} at ({}, {})".format(ids, coord[0], coord[1]))
    if issues:
        print("{}:".format(r['filename']))
        for iss in issues:
            print(iss)
        print()
    else:
        print("{}: CLEAN".format(r['filename']))
