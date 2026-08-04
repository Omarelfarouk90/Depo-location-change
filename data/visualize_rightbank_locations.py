"""
Visualize the locations in the right-bank-only instance to verify
all locations are on the east side of the Scheldt river (city center side).
"""
import folium

# Coordinates from the generated instance
locations = {
    'Depots': {
        0: {'coords': [4.402464, 51.219448], 'name': 'Antwerp Central Station'},
        1: {'coords': [4.421159, 51.221110], 'name': 'Port of Antwerp'}
    },
    'Customers': {
        2: {'coords': [4.4172, 51.2178], 'name': 'Rubenshuis'},
        3: {'coords': [4.4051, 51.2282], 'name': 'Park Spoor Noord'},
        4: {'coords': [4.4699, 51.2093], 'name': 'Rivierenhof Park'},
        5: {'coords': [4.4140, 51.1895], 'name': 'Zurenborg'},
        6: {'coords': [4.4350, 51.2300], 'name': 'Sportpaleis area'},
        7: {'coords': [4.4110, 51.2209], 'name': 'Meir shopping street'},
        8: {'coords': [4.4205, 51.2165], 'name': 'Diamond District'},
        9: {'coords': [4.4290, 51.2245], 'name': 'Borgerhout'},
        10: {'coords': [4.4158, 51.2120], 'name': 'Southern district'},
        11: {'coords': [4.4520, 51.2180], 'name': 'Berchem'}
    }
}

# Create map centered on Antwerp
m = folium.Map(
    location=[51.2194, 4.4025],  # Center of Antwerp
    tiles='OpenStreetMap',
    zoom_start=13
)

# Add a line to show the approximate location of the Scheldt river
# The river runs roughly north-south through longitude ~4.40
river_line = [
    [51.260, 4.400],
    [51.250, 4.398],
    [51.240, 4.397],
    [51.230, 4.398],
    [51.220, 4.400],
    [51.210, 4.402],
    [51.200, 4.405],
    [51.190, 4.408],
    [51.180, 4.410]
]

folium.PolyLine(
    river_line,
    color='blue',
    weight=5,
    opacity=0.6,
    popup='Scheldt River (approximate)'
).add_to(m)

# Add depot markers (green)
for depot_id, info in locations['Depots'].items():
    lon, lat = info['coords']
    folium.Marker(
        location=[lat, lon],
        popup=f"Depot {depot_id}: {info['name']}",
        icon=folium.Icon(color='green', icon='home', prefix='fa'),
        tooltip=f"Depot {depot_id}"
    ).add_to(m)

# Add customer markers (red)
for customer_id, info in locations['Customers'].items():
    lon, lat = info['coords']
    folium.Marker(
        location=[lat, lon],
        popup=f"Customer {customer_id}: {info['name']}<br>Lon: {lon:.4f}",
        icon=folium.Icon(color='red', icon='shopping-cart', prefix='fa'),
        tooltip=f"Customer {customer_id}"
    ).add_to(m)

# Add a legend
legend_html = '''
<div style="position: fixed; 
            bottom: 50px; right: 50px; width: 220px; height: 140px; 
            background-color: white; border:2px solid grey; z-index:9999; 
            font-size:14px; padding: 10px">
<p><strong>Legend</strong></p>
<p><i class="fa fa-home" style="color:green"></i> Depots (2)</p>
<p><i class="fa fa-shopping-cart" style="color:red"></i> Customers (10)</p>
<p style="color:blue; font-weight:bold;">━━━ Scheldt River</p>
<p style="font-size:11px; margin-top:10px;">All locations are on the<br>
<b>RIGHT BANK</b> (east/city center side)</p>
</div>
'''
m.get_root().html.add_child(folium.Element(legend_html))

# Save map
output_file = '/home/omar/Documents/VRP-Grocery-update-1/Grocery_vrp_structured/data/rightbank_locations_map.html'
m.save(output_file)

print("="*70)
print("MAP GENERATED SUCCESSFULLY")
print("="*70)
print(f"Output file: {output_file}")
print()
print("LOCATION SUMMARY:")
print("-"*70)
print("Depots:")
for depot_id, info in locations['Depots'].items():
    lon, lat = info['coords']
    print(f"  {depot_id}: {info['name']:30s} [Lon: {lon:.4f}, Lat: {lat:.4f}]")

print("\nCustomers:")
for customer_id, info in locations['Customers'].items():
    lon, lat = info['coords']
    side = "RIGHT BANK ✓" if lon > 4.40 else "LEFT BANK ✗"
    print(f"  {customer_id:2d}: {info['name']:30s} [Lon: {lon:.4f}] {side}")

print("-"*70)
print("\nVERIFICATION:")
all_on_right = all(info['coords'][0] > 4.40 for info in locations['Customers'].values())
if all_on_right:
    print("✓ ALL customers are on the RIGHT BANK (city center side)")
else:
    print("✗ Some customers are on the LEFT BANK")
print("="*70)
