#!/usr/bin/env python3
"""
Script to add FIXED_COST column to DEPOTS section in all instance files.
Assigns realistic depot activation costs based on depot characteristics.
"""

import os
import glob

# Depot cost assignment strategy (can be customized)
DEPOT_COSTS = {
    0: 50.0,   # Base depot - lower cost
    1: 75.0,   # Secondary depot - moderate cost
    2: 100.0,  # Third depot - higher cost
    3: 125.0,  # Fourth depot - even higher
    4: 150.0,  # Fifth depot - highest
}
DEFAULT_DEPOT_COST = 80.0  # For any depot ID not in the dict

def update_instance_file(filepath):
    """Update a single instance file to add FIXED_COST to DEPOTS section."""
    print(f"Processing: {os.path.basename(filepath)}")
    
    with open(filepath, 'r') as f:
        lines = f.readlines()
    
    updated_lines = []
    in_depots_section = False
    depot_header_updated = False
    
    for line in lines:
        stripped = line.strip()
        
        # Check if entering DEPOTS section
        if stripped.startswith("DEPOTS"):
            in_depots_section = True
            updated_lines.append(line)
            continue
        
        # Check if leaving DEPOTS section (new section starts)
        if in_depots_section and stripped and not stripped[0].isdigit() and stripped != "ID XCOORD YCOORD START_PERIOD END_PERIOD VEHICLE_TYPE":
            in_depots_section = False
        
        # Update DEPOTS header line
        if in_depots_section and stripped.startswith("ID XCOORD YCOORD"):
            updated_lines.append("ID XCOORD YCOORD START_PERIOD END_PERIOD VEHICLE_TYPE FIXED_COST\n")
            depot_header_updated = True
            continue
        
        # Update depot data lines
        if in_depots_section and stripped and stripped[0].isdigit():
            parts = stripped.split()
            if len(parts) >= 6:  # Valid depot line
                depot_id = int(parts[0])
                depot_cost = DEPOT_COSTS.get(depot_id, DEFAULT_DEPOT_COST)
                # Add FIXED_COST as the last column
                updated_line = f"{' '.join(parts)} {depot_cost}\n"
                updated_lines.append(updated_line)
                continue
        
        # Keep all other lines as-is
        updated_lines.append(line)
    
    # Write updated content back to file
    with open(filepath, 'w') as f:
        f.writelines(updated_lines)
    
    print(f"  ✓ Updated {os.path.basename(filepath)}")

def main():
    """Process all .txt files in the data directory."""
    # Get script directory
    script_dir = os.path.dirname(os.path.abspath(__file__))
    
    # Find all .txt files
    pattern = os.path.join(script_dir, "*.txt")
    files = glob.glob(pattern)
    
    if not files:
        print("No .txt files found in data directory!")
        return
    
    print(f"\nFound {len(files)} instance files to update.\n")
    
    # Process each file
    for filepath in sorted(files):
        try:
            update_instance_file(filepath)
        except Exception as e:
            print(f"  ✗ Error processing {os.path.basename(filepath)}: {e}")
    
    print(f"\n✓ Successfully updated {len(files)} instance files with depot costs!")
    print("\nDepot cost assignment:")
    for depot_id, cost in sorted(DEPOT_COSTS.items()):
        print(f"  Depot {depot_id}: €{cost}")
    print(f"  Other depots: €{DEFAULT_DEPOT_COST} (default)")

if __name__ == "__main__":
    main()
