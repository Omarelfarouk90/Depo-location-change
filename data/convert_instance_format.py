"""
Script to convert existing instance files to new format with product demands merged into customer data
"""

def convert_instance_file(input_filename, output_filename):
    """
    Converts instance file from separate PRODUCTS section to merged format
    Returns: 'converted', 'skipped', or 'error'
    """
    with open(input_filename, 'r') as f:
        content = f.read()
    
    # Check if already converted (has PRODUCT_A in CUSTOMERS header)
    if 'CUSTOMERS :' in content:
        customers_section_start = content.find('CUSTOMERS :')
        next_section = content.find('\n\n', customers_section_start)
        customers_section = content[customers_section_start:next_section]
        if 'PRODUCT_A' in customers_section:
            return 'skipped'
    
    lines = content.split('\n')
    
    # Parse CUSTOMERS data
    customers = []
    in_customers = False
    for line in lines:
        if line.strip() == 'CUSTOMERS :':
            in_customers = True
            continue
        if in_customers:
            if line.strip() == '' or line.strip().endswith(':'):
                break
            if not line.strip().startswith('ID XCOORD'):
                parts = line.strip().split()
                if parts and parts[0].isdigit():
                    customers.append({'id': int(parts[0]), 'data': line})
    
    # Parse PRODUCTS data
    products = {}
    in_products = False
    for line in lines:
        if line.strip() == 'PRODUCTS :':
            in_products = True
            continue
        if in_products:
            if line.strip() == '' or line.strip().endswith(':'):
                break
            if not line.strip().startswith('CUST_ID'):
                parts = line.strip().split()
                if parts and parts[0].isdigit():
                    cust_id = int(parts[0])
                    products[cust_id] = ' '.join(parts[1:])
    
    # Build the new content
    new_lines = []
    in_customers = False
    in_products = False
    skip_next_empty = False
    
    for line in lines:
        stripped = line.strip()
        
        # Skip PRODUCTS section entirely
        if stripped == 'PRODUCTS :':
            in_products = True
            skip_next_empty = True
            continue
        
        if in_products:
            if stripped == '' or stripped.endswith(':'):
                in_products = False
                if stripped.endswith(':'):
                    # This is the start of next section, include it
                    new_lines.append(line)
                continue
            else:
                # Skip product lines
                continue
        
        # Handle CUSTOMERS section
        if stripped == 'CUSTOMERS :':
            in_customers = True
            new_lines.append(line)
            continue
        
        if in_customers:
            # Modify the header to add product columns
            if stripped.startswith('ID XCOORD'):
                new_lines.append(line + ' PRODUCT_A PRODUCT_B')
                continue
            
            # Add products to customer data lines
            if stripped and not stripped.endswith(':'):
                parts = stripped.split()
                if parts and parts[0].isdigit():
                    cust_id = int(parts[0])
                    if cust_id in products:
                        new_lines.append(line + ' ' + products[cust_id])
                    else:
                        new_lines.append(line)
                    continue
                    
            # Empty line or next section - end of customers
            if stripped == '' or stripped.endswith(':'):
                in_customers = False
                new_lines.append(line)
                continue
        
        # Add all other lines
        new_lines.append(line)
    
    # Write the new file
    with open(output_filename, 'w') as f:
        f.write('\n'.join(new_lines))
    
    return 'converted'

if __name__ == "__main__":
    import os
    import glob
    
    # Get all .txt files in current directory
    txt_files = glob.glob('*.txt')
    
    print(f"Found {len(txt_files)} instance files to convert\n")
    
    converted_count = 0
    skipped_count = 0
    error_count = 0
    
    for filename in sorted(txt_files):
        try:
            print(f"Processing {filename}...")
            result = convert_instance_file(filename, filename)
            if result == 'converted':
                print(f"  ✓ {filename} converted successfully")
                converted_count += 1
            elif result == 'skipped':
                print(f"  ⊘ {filename} already in new format, skipped")
                skipped_count += 1
        except FileNotFoundError:
            print(f"  ✗ {filename} not found")
            error_count += 1
        except Exception as e:
            print(f"  ✗ Error: {e}")
            error_count += 1
    
    print(f"\n{'='*60}")
    print(f"Conversion Summary:")
    print(f"  Total files found: {len(txt_files)}")
    print(f"  Successfully converted: {converted_count}")
    print(f"  Skipped (already converted): {skipped_count}")
    print(f"  Errors: {error_count}")
    print(f"{'='*60}")
