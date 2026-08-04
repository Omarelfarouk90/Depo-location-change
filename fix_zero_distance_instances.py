#!/usr/bin/env python
"""
Batch process the 4 problematic instances with local OSRM server
Fixes zero-distance issues in actual_instance1.txt, 14, 21, and 22
"""
import sys
import os

# Add current directory to path
sys.path.insert(0, os.path.dirname(__file__))

from update_instance_with_osrm import VRPInstanceOSRMUpdater

def main():
    print("="*70)
    print("FIX ZERO-DISTANCE INSTANCES WITH LOCAL OSRM")
    print("="*70)
    print()
    print("This will update 4 instances:")
    print("  - actual_instance1.txt  (6 zero-distance pairs)")
    print("  - actual_instance14.txt (2 zero-distance pairs)")
    print("  - actual_instance21.txt (12 zero-distance pairs)")
    print("  - actual_instance22.txt (12 zero-distance pairs)")
    print()
    print("Local OSRM server: http://localhost:5000")
    print("Backups saved in: data/backups_before_osrm_fix/")
    print()
    
    # Initialize updater with LOCAL OSRM server
    updater = VRPInstanceOSRMUpdater(osrm_profile='car')
    updater.osrm_base_url = "http://localhost:5000"  # Override to use local server
    
    instances = [
        ('data/actual_instance1.txt', 'data/actual_instance1.txt'),
        ('data/actual_instance14.txt', 'data/actual_instance14.txt'),
        ('data/actual_instance21.txt', 'data/actual_instance21.txt'),
        ('data/actual_instance22.txt', 'data/actual_instance22.txt'),
    ]
    
    failed = []
    
    for i, (input_file, output_file) in enumerate(instances, 1):
        print(f"\n{'='*70}")
        print(f"Processing {i}/4: {os.path.basename(input_file)}")
        print(f"{'='*70}")
        
        try:
            updater.update_instance_with_osrm(input_file, output_file)
            print(f"[OK] Successfully updated {os.path.basename(output_file)}")
        except Exception as e:
            print(f"[FAIL] Failed to update {os.path.basename(output_file)}: {e}")
            failed.append(os.path.basename(input_file))
    
    print("\n" + "="*70)
    if not failed:
        print("[OK] ALL INSTANCES SUCCESSFULLY UPDATED")
        print("="*70)
        print("\nBackups saved in: data/backups_before_osrm_fix/")
        print("\nNext steps:")
        print("  1. Run verification: python verify_fixed_instances.py")
        print("  2. Test with metaheuristic solver: julia main_meta_withoutRL.jl")
        print("  3. Test with exact solver: julia main_exact_optimized.jl")
        return 0
    else:
        print("[FAIL] SOME INSTANCES FAILED")
        print("="*70)
        print(f"\nFailed instances: {', '.join(failed)}")
        print("\nTo restore from backups:")
        print("  cp data/backups_before_osrm_fix/*.txt data/")
        return 1

if __name__ == "__main__":
    sys.exit(main())
