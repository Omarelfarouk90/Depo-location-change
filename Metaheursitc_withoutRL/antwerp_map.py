import folium
from folium.plugins import AntPath
from openrouteservice import Client

# Initialize the OpenRouteService client with your API key
client = Client(key='5b3ce3597851110001cf62487449818b84a94168a197b7f5fb28316f')

# Coordinates dictionary
coordinates_dict = {
    0:[4.402464, 51.219448], # Antwerp Central Station
    1:[4.421159, 51.221110],  # Port of Antwerp
    2:[4.441356083444702, 51.22047510926326],   # Grote Markt
    3:[4.437860568670704, 51.21632828450838],   # Rubenshuis
    4:[4.386239133186926, 51.2359920353059],   # Museum aan de Stroom (MAS)
    5:[4.3971265790376695, 51.249759369598465],   # Park Spoor Noord
    6:[4.40890737096623, 51.22667596742774],   # Rivierenhof Park
    7:[4.390299487639087, 51.243635910364574],   # Plantin-Moretus Museum
    8:[4.390543739215591, 51.21733552507941],   # Zurenborg
    9:[4.387724507071131, 51.20606795135968],   # Red Star Line Museum
    10:[4.449428385749942, 51.21746186145459],   # Sportpaleis
    11:[4.390356951597409, 51.21194614211174]    # Left Bank (Linkeroever)
}

delivery_lock=[2,3,4,5,6,7,8,9,10,11]
coordinates = [1 ,2 ,3 ,10 ,4 ,8 , 9 , 6 ,1]
coordinates2 = [0, 11,7,5,0]
#coordinates3 = [1, 12, 11, 8, 1]
Pick_up = [0,1]

def get_coordinates(indices):
    return [coordinates_dict[i] for i in indices]

m = folium.Map(location=[51.223461, 4.407545], tiles='cartodbpositron', zoom_start=13)

# Add markers for all locations
for idx, (key, coords) in enumerate(coordinates_dict.items()):
    folium.Marker(location=list(reversed(coords)),
                  icon=folium.Icon(icon='info-sign', prefix='fa', color='blue'),
                  popup=folium.Popup("ID: {}".format(key))).add_to(m)

# Get coordinates for the input indices
selected_delivery_lock = get_coordinates(delivery_lock)
selected_pickup = get_coordinates(Pick_up)




#adding markers
for idx, coords in enumerate(selected_delivery_lock):
    folium.Marker(location=list(reversed(coords)),icon=folium.Icon(icon='delivery', prefix='fa', color='orange'),
                 popup=folium.Popup("ID: {}".format(idx))).add_to(m)

for idx, coords in enumerate(selected_pickup):
    folium.Marker(location=list(reversed(coords)),icon=folium.Icon(icon='archive', prefix='fa', color='green'),
                 popup=folium.Popup("ID: {}".format(idx))).add_to(m)

# Get coordinates for routes
selected_coordinates = get_coordinates(coordinates)
selected_coordinates2 = get_coordinates(coordinates2)
#selected_coordinates3 = get_coordinates(coordinates3)

# Request the routes
route1 = client.directions(coordinates=selected_coordinates, profile='driving-car', format='geojson')
route2 = client.directions(coordinates=selected_coordinates2, profile='cycling-regular', format='geojson')
#route3 = client.directions(coordinates=selected_coordinates3, profile='cycling-regular', format='geojson')

# Extract coordinates from routes
route1_coords = [list(reversed(coord)) for coord in route1['features'][0]['geometry']['coordinates']]
route2_coords = [list(reversed(coord)) for coord in route2['features'][0]['geometry']['coordinates']]
#route3_coords = [list(reversed(coord)) for coord in route3['features'][0]['geometry']['coordinates']]

# After AntPath for route1
# # For route1
# folium.Marker(
#     location=route1_coords[0],
#     icon=folium.Icon(color='green', icon='play', prefix='fa'),
#     popup='Start'
# ).add_to(m)

# folium.Marker(
#     location=route1_coords[-1],
#     icon=folium.Icon(color='red', icon='stop', prefix='fa'),
#     popup='End'
# ).add_to(m)

# # After AntPath for route2
# folium.PolyLine(route2_coords, color='blue').add_to(m)
# PolyLineTextPath(
#     folium.PolyLine(route2_coords),
#     '➔',
#     repeat=True,
#     offset=10,
#     attributes={'fill': 'blue', 'font-weight': 'bold', 'font-size': '18'}
# ).add_to(m)

# # After AntPath for route3
# folium.PolyLine(route3_coords, color='purple').add_to(m)
# PolyLineTextPath(
#     folium.PolyLine(route3_coords),
#     '➔',
#     repeat=True,
#     offset=10,
#     attributes={'fill': 'purple', 'font-weight': 'bold', 'font-size': '18'}
# ).add_to(m)
# Draw AntPath routes (as before)
AntPath(
    route1_coords,'➔',
    color='Black',
    weight=5,
    dash_array=[20, 30],
    delay=1200,
    pulse_color='#FFFFFF'
).add_to(m)

AntPath(
    route2_coords,
    color='blue',
    weight=5,
    dash_array=[20, 30],
    delay=1200,
    pulse_color='#FFFFFF'
).add_to(m)

# AntPath(
#     route3_coords,
#     color='purple',
#     weight=5,
#     dash_array=[20, 30],
#     delay=1200,
#     pulse_color='#FFFFFF'
# ).add_to(m)

# Step-by-step customer marker animation
animated_coords = selected_coordinates + selected_coordinates2
animated_coords_js = ',\n'.join([
    f'[{latlng[1]}, {latlng[0]}]' for latlng in animated_coords
])

animation_js = f"""
<script>
    var animatedPoints = [{animated_coords_js}];
    var delay = 800;

    function dropMarker(i) {{
        if (i >= animatedPoints.length) return;
        var coord = animatedPoints[i];
        var marker = L.marker(coord, {{
            icon: L.icon({{
                iconUrl: 'https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.7.1/images/marker-icon.png',
                shadowUrl: 'https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.7.1/images/marker-shadow.png'
            }})
        }}).addTo({{ map_name }});
        setTimeout(function() {{
            dropMarker(i + 1);
        }}, delay);
    }}

    setTimeout(function() {{
        dropMarker(0);
    }}, 1000);
</script>
"""

# Inject JavaScript into map
from branca.element import Template, MacroElement
animation_template = Template(animation_js.replace('{ map_name }', m.get_name()))
macro = MacroElement()
macro._template = animation_template
m.get_root().add_child(macro)

# Add legend
legend_html = '''
     <div style="position: fixed;
     bottom: 50px; left: 50px; width: 200px; height: auto;
     border:2px solid grey; z-index:9999; font-size:14px;
     background-color:white;
     ">
     &nbsp; <strong>Legend</strong> <br>
     &nbsp; <i class="fa fa-bicycle" style="color:blue"></i> Van period  1<br>
     &nbsp; <i class="fa fa-bicycle" style="color:black"></i> Cargobike Period 1<br>

     &nbsp; <i class="fa fa-archive" style="color:green"></i> Depot<br>
     &nbsp; <i class="fa fa-map-marker" style="color:orange"></i> Delivery
     </div>
'''
m.get_root().html.add_child(folium.Element(legend_html))

# Display the map
m.save("antwerp_map.html")
print("Map saved to antwerp_map.html")