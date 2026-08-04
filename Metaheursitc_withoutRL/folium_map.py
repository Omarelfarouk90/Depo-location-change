
import folium
from folium.plugins import AntPath
import requests

# Coordinates dictionary
coordinates_dict = {
    0:[4.402464, 51.219448], # Antwerp Central Station
    1:[4.421159, 51.221110], # Port of Antwerp
    2:[4.3995, 51.2154],     # Grote Markt
    3:[4.4172, 51.2178],     # Rubenshuis
    4:[4.3837, 51.2211],     # MAS
    5:[4.4051, 51.2282],     # Park Spoor Noord
    6:[4.4699, 51.2093],     # Rivierenhof Park
    7:[4.3980, 51.2066],     # Plantin-Moretus Museum
    8:[4.4140, 51.1895],     # Zurenborg
    9:[4.3850, 51.2250],     # Red Star Line Museum
    10:[4.4350, 51.2300],    # Sportpaleis
    11:[4.3700, 51.2100]     # Left Bank
}

delivery_lock = [2,3,4,5,6,7,8,9,10,11]
coordinates = [0 , 2 , 7 , 11 , 4 , 9 , 8 , 3 , 5 , 0]
coordinates2 = [1 , 10 , 6 , 1]
Pick_up = [0,1]

def get_coordinates(indices):
    return [coordinates_dict[i] for i in indices]

def get_osrm_route(coords, profile='driving'):
    coord_str = ';'.join([f"{c[0]},{c[1]}" for c in coords])
    url = f"http://router.project-osrm.org/route/v1/{profile}/{coord_str}?overview=full&geometries=geojson"
    response = requests.get(url)
    if response.status_code == 200:
        data = response.json()
        return [list(reversed(coord)) for coord in data['routes'][0]['geometry']['coordinates']]
    else:
        print("OSRM request failed:", response.text)
        return []

# Create map
m = folium.Map(location=[51.223461, 4.407545], tiles='cartodbpositron', zoom_start=13)

# Add markers
for idx, (key, coords) in enumerate(coordinates_dict.items()):
    folium.Marker(location=list(reversed(coords)),
                  icon=folium.Icon(icon='info-sign', prefix='fa', color='blue'),
                  popup=f"ID: {key}").add_to(m)

for idx, coords in enumerate(get_coordinates(delivery_lock)):
    folium.Marker(location=list(reversed(coords)),
                  icon=folium.Icon(icon='delivery', prefix='fa', color='orange'),
                  popup=f"Delivery {idx}").add_to(m)

for idx, coords in enumerate(get_coordinates(Pick_up)):
    folium.Marker(location=list(reversed(coords)),
                  icon=folium.Icon(icon='archive', prefix='fa', color='green'),
                  popup=f"Depot {idx}").add_to(m)

# Get routes from OSRM
route1_coords = get_osrm_route(get_coordinates(coordinates), profile='driving')
route2_coords = get_osrm_route(get_coordinates(coordinates2), profile='cycling')

# Draw routes
AntPath(route1_coords, color='black', weight=5, dash_array=[20, 30], delay=1200, pulse_color='#FFFFFF').add_to(m)
AntPath(route2_coords, color='blue', weight=5, dash_array=[20, 30], delay=1200, pulse_color='#FFFFFF').add_to(m)

# Add legend
legend_html = '''
     <div style="position: fixed;
     bottom: 50px; left: 50px; width: 200px; height: auto;
     border:2px solid grey; z-index:9999; font-size:14px;
     background-color:white;
     ">
     &nbsp; <strong>Legend</strong> <br>
     &nbsp; <i class="fa fa-bicycle" style="color:blue"></i> Cargobike Period 1<br>
     &nbsp; <i class="fa fa-bicycle" style="color:black"></i> Cargobike Period 2<br>
     &nbsp; <i class="fa fa-archive" style="color:green"></i> Depot<br>
     &nbsp; <i class="fa fa-truck" style="color:orange"></i> Delivery
     </div>
'''
m.get_root().html.add_child(folium.Element(legend_html))

# Save map
m.save("antwerp_osrm_map.html")
print("Map saved to antwerp_osrm_map.html")
