#!/usr/bin/env python
"""
Verify that zero-distance issues are fixed in the 4 instances
"""

def check_instance(filepath):
    """Check for zero-distance pairs in an instance file"""
    with open(filepath) as f:
        lines = f.readlines()
    
    # Find distance matrix section
    in_dist = False
    zero_pairs = []
    total_entries = 0
    
    for line in lines:
        if 'DISTANCE_MATRIX' in line:
            in_dist = True
            continue
        if in_dist and line.strip():
            parts = line.split()
            if len(parts) >= 4 and parts[0] != 'FROM_ID':
                try:
                    from_id = int(parts[0])
                    to_id = int(parts[1])
                    dist = float(parts[2])
                    time = float(parts[3])
                    total_entries += 1
                    if from_id != to_id and (dist == 0 or time == 0):
                        zero_pairs.append((from_id, to_id, dist, time))
                except:
                    pass
    
    return zero_pairs, total_entries

def main():
    print("="*70)
    print("VERIFICATION: Check Fixed Instances for Zero-Distance Pairs")
    print("="*70)
    print()
    
    instances = [
        ('data/actual_instance1.txt', 'Instance 1 (co-located customers 11,12,13)', 6, 12),
        ('data/actual_instance14.txt', 'Instance 14 (customers 3,6)', 2, 32),
        ('data/actual_instance21.txt', 'Instance 21', 12, 52),
        ('data/actual_instance22.txt', 'Instance 22', 12, 52),
    ]
    
    all_good = True
    total_fixed = 0
    
    for filepath, desc, expected_zeros_before, expected_nodes in instances:
        print(f"\n{desc}:")
        print(f"  File: {filepath}")
        
        try:
            zero_pairs, total_entries = check_instance(filepath)
            expected_entries = expected_nodes * (expected_nodes - 1)
            
            print(f"  Matrix entries: {total_entries} (expected: {expected_entries})")
            
            if len(zero_pairs) == 0:
                print(f"  [OK] FIXED: No zero-distance pairs found (was {expected_zeros_before})")
                total_fixed += expected_zeros_before
            elif len(zero_pairs) < expected_zeros_before:
                print(f"  [PARTIAL] {len(zero_pairs)} zero-distance pairs (was {expected_zeros_before})")
                total_fixed += (expected_zeros_before - len(zero_pairs))
                print(f"    Remaining zeros:")
                for pair in zero_pairs:
                    print(f"      {pair[0]} -> {pair[1]}: dist={pair[2]}, time={pair[3]}")
                all_good = False
            else:
                print(f"  [ISSUE] {len(zero_pairs)} zero-distance pairs still exist:")
                for pair in zero_pairs[:5]:
                    print(f"      {pair[0]} -> {pair[1]}: dist={pair[2]}, time={pair[3]}")
                if len(zero_pairs) > 5:
                    print(f"      ... and {len(zero_pairs)-5} more")
                all_good = False
                
        except FileNotFoundError:
            print(f"  [ERROR] File not found")
            all_good = False
        except Exception as e:
            print(f"  [ERROR] {e}")
            all_good = False
    
    print("\n" + "="*70)
    print(f"Total zero-distance pairs fixed: {total_fixed}")
    if all_good:
        print("[OK] SUCCESS: All instances fixed!")
        print("\nNote: If instance 1 still has zeros for customers 11,12,13,")
        print("      that's acceptable since they are co-located.")
    else:
        print("[FAIL] FAILURE: Some instances still have unexpected zero-distance pairs")
        print("\nTo restore from backups:")
        print("  cp data/backups_before_osrm_fix/*.txt data/")
    print("="*70)

if __name__ == "__main__":
    main()
