"""
Script to add CAPACITY_A and CAPACITY_B columns to DEPOTS section in all instance files.
Sets depot capacity to 60 units per compartment (5x largest vehicle capacity of 12).
"""

import os
import glob

# Configuration
DATA_DIR = "data"
CAPACITY_A = 60
CAPACITY_B = 60

def update_instance_file(filepath):
    """Update a single instance file to add depot capacity columns."""
    print(f"Processing: {filepath}")
    
    with open(filepath, 'r') as f:
        lines = f.readlines()
    
    updated_lines = []
    in_depots_section = False
    header_line_found = False
    
    for line in lines:
        stripped = line.strip()
        
        # Check if we're entering DEPOTS section
        if stripped == "DEPOTS :":
            in_depots_section = True
            header_line_found = False
            updated_lines.append(line)
            continue
        
        # Check if we're leaving DEPOTS section
        if in_depots_section and stripped == "":
            in_depots_section = False
            updated_lines.append(line)
            continue
        
        # Process DEPOTS section
        if in_depots_section:
            # Update header line
            if not header_line_found and "ID" in stripped and "XCOORD" in stripped:
                # Check if CAPACITY columns already exist
                if "CAPACITY_A" in stripped and "CAPACITY_B" in stripped:
                    print(f"  ⚠️  Capacity columns already exist, skipping: {filepath}")
                    return False
                
                # Add new columns to header
                updated_line = line.rstrip() + " CAPACITY_A CAPACITY_B\n"
                updated_lines.append(updated_line)
                header_line_found = True
                continue
            
            # Update depot data lines (skip empty lines and header)
            if header_line_found and stripped and not stripped.startswith("ID"):
                parts = line.split()
                if len(parts) >= 7:  # Should have 7 columns: ID, XCOORD, YCOORD, START_PERIOD, END_PERIOD, VEHICLE_TYPE, FIXED_COST
                    # Add capacity values
                    updated_line = line.rstrip() + f" {CAPACITY_A} {CAPACITY_B}\n"
                    updated_lines.append(updated_line)
                    continue
        
        # Keep all other lines unchanged
        updated_lines.append(line)
    
    # Write updated content
    with open(filepath, 'w') as f:
        f.writelines(updated_lines)
    
    print(f"  ✓ Updated successfully")
    return True

def main():
    """Process all instance files in the data directory."""
    pattern = os.path.join(DATA_DIR, "actual_instance*.txt")
    files = glob.glob(pattern)
    
    if not files:
        print(f"No files found matching: {pattern}")
        return
    
    print(f"Found {len(files)} instance files to update\n")
    
    updated_count = 0
    skipped_count = 0
    
    for filepath in sorted(files):
        was_updated = update_instance_file(filepath)
        if was_updated:
            updated_count += 1
        else:
            skipped_count += 1
        print()
    
    print("=" * 60)
    print(f"Summary:")
    print(f"  Updated: {updated_count} files")
    print(f"  Skipped: {skipped_count} files")
    print(f"  Total:   {len(files)} files")
    print("=" * 60)

if __name__ == "__main__":
    main()
