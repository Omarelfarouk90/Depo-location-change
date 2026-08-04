import folium
from folium.plugins import AntPath
import requests
import json
import os

# -----------------------------
# 1. Coordinates (example)
# -----------------------------
coordinates_dict = {
    0:[4.402464, 51.219448],  # Antwerp Central Station
    1:[4.421159, 51.221110],  # Port of Antwerp
    2:[4.3995, 51.2154],      
    3:[4.4172, 51.2178],      
    4:[4.3837, 51.2211],      
    5:[4.4051, 51.2282],      
    6:[4.4699, 51.2093],      
    7:[4.3980, 51.2066],      
    8:[4.4140, 51.1895],      
    9:[4.3850, 51.2250],      
    10:[4.4350, 51.2300],     
    11:[4.3700, 51.2100]      
}

delivery_lock = [2,3,4,5,6,7,8,9,10,11]
coordinates_route1 = [0 , 2 , 7 , 11 , 4 , 9 , 8 , 3 , 5 , 0]
coordinates_route2 = [1 , 10 , 6 , 1]
Pick_up = [0,1]

def get_coordinates(indices):
    return [coordinates_dict[i] for i in indices]

# -----------------------------
# 2. Offline / Local OSRM routing
# -----------------------------
ROUTE_CACHE_FILE = "route_cache.json"

def get_osrm_route(coords, profile='driving'):
    # Use cached routes if available
    cache_key = f"{profile}-" + "-".join(map(str, coords))
    if os.path.exists(ROUTE_CACHE_FILE):
        with open(ROUTE_CACHE_FILE, "r") as f:
            cache = json.load(f)
        if cache_key in cache:
            return cache[cache_key]

    # OSRM request (local server at localhost:5000)
    coord_str = ";".join([f"{c[0]},{c[1]}" for c in coords])
    url = f"http://localhost:5000/route/v1/{profile}/{coord_str}?overview=full&geometries=geojson"
    response = requests.get(url)
    if response.status_code == 200:
        data = response.json()
        route = [list(reversed(c)) for c in data['routes'][0]['geometry']['coordinates']]
        # save to cache
        if os.path.exists(ROUTE_CACHE_FILE):
            with open(ROUTE_CACHE_FILE, "r") as f:
                cache = json.load(f)
        else:
            cache = {}
        cache[cache_key] = route
        with open(ROUTE_CACHE_FILE, "w") as f:
            json.dump(cache, f)
        return route
    else:
        print("OSRM request failed:", response.text)
        return []

# -----------------------------
# 3. Create Folium map
# -----------------------------
m = folium.Map(location=[51.223461, 4.407545], zoom_start=13, tiles=None)

# Optional: load offline tiles (replace with your offline tiles folder)
# folium.TileLayer(tiles='antwerp_tiles/{z}/{x}/{y}.png', attr='Offline', name='offline').add_to(m)

# -----------------------------
# 4. Add markers
# -----------------------------
for key, coords in coordinates_dict.items():
    folium.Marker(
        location=list(reversed(coords)),
        icon=folium.Icon(icon='info-sign', prefix='fa', color='blue'),
        popup=f"ID: {key}"
    ).add_to(m)

for idx, coords in enumerate(get_coordinates(delivery_lock)):
    folium.Marker(
        location=list(reversed(coords)),
        icon=folium.Icon(icon='truck', prefix='fa', color='orange'),
        popup=f"Delivery {idx}"
    ).add_to(m)

for idx, coords in enumerate(get_coordinates(Pick_up)):
    folium.Marker(
        location=list(reversed(coords)),
        icon=folium.Icon(icon='archive', prefix='fa', color='green'),
        popup=f"Depot {idx}"
    ).add_to(m)

# -----------------------------
# 5. Get routes
# -----------------------------
route1_coords = get_osrm_route(get_coordinates(coordinates_route1), profile='driving')
route2_coords = get_osrm_route(get_coordinates(coordinates_route2), profile='cycling')

# -----------------------------
# 6. Draw routes
# -----------------------------
if route1_coords:
    AntPath(route1_coords, color='black', weight=5, dash_array=[20,30], delay=1200, pulse_color='#FFFFFF').add_to(m)
if route2_coords:
    AntPath(route2_coords, color='blue', weight=5, dash_array=[20,30], delay=1200, pulse_color='#FFFFFF').add_to(m)

# -----------------------------
# 7. Add legend
# -----------------------------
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

# -----------------------------
# 8. Save map
# -----------------------------
m.save("antwerp_offline_map.html")
print("Map saved to antwerp_offline_map.html")

# -----------------------------
#OSRM Instructions for installation 
# -----------------------------

# ✅ Step 1 — Download Docker Desktop for Windows

# Official link: https://www.docker.com/products/docker-desktop

# Download Docker Desktop Installer.exe

# ✅ Step 2 — Install Docker Desktop

# Run the installer.

# Check “Use WSL 2 instead of Hyper-V”.

# Complete installation and reboot if prompted.

# ✅ Step 3 — Test Docker installation

# Open PowerShell and run:

# docker --version
# docker run hello-world


# The first command shows Docker version.

# The second command downloads a test image and runs it.

# If it prints a “Hello from Docker!” message → installation works.

# ✅ Step 4 — Add your user to Docker group (optional)

# Normally on Windows, Docker Desktop lets your user run Docker without sudo. You usually don’t need to do anything else.


# ✅ Step 5 — Rename the file

# Rename your map to something simple without dashes or spaces, e.g.:

# C:\osrm_data\belgium.osm.pbf

# ✅ Step 6 — Use correct Docker command

# Windows paths must be converted to Docker volume format. For C:\osrm_data, use:

# /c/osrm_data


# Docker on Windows maps C:\ → /c/ inside the container.

# ✅ Step 7 — Extract the map

# Download the map of Belgium from https://download.geofabrik.de/europe/belgium-latest.osm.pbf

# Open PowerShell and run each command one by one:

# docker run -t -v /c/osrm_data:/data osrm/osrm-backend osrm-extract -p /opt/car.lua /data/belgium.osm.pbf
# docker run -t -v /c/osrm_data:/data osrm/osrm-backend osrm-partition /data/belgium.osrm
# docker run -t -v /c/osrm_data:/data osrm/osrm-backend osrm-customize /data/belgium.osrm


# -v /c/osrm_data:/data → maps your Windows folder into Docker.

# /data/belgium.osrm → file inside Docker container.

# ✅ Step 8 — Run the OSRM server
# docker run -t -i -p 5000:5000 -v /c/osrm_data:/data osrm/osrm-backend osrm-routed --algorithm=MLD /data/belgium.osrm


# Keep this PowerShell window open while using Python.

# Server is now running on http://localhost:5000.

# ✅ Step 9 — Test it

# In your browser:

# http://localhost:5000/route/v1/driving/4.402464,51.219448;4.3995,51.2154?overview=full&geometries=geojson


# You should see JSON coordinates.

# In case of Linux usage 

#sudo docker pull osrm/osrm-backend

#sudo docker run -t -v $(pwd):/data osrm/osrm-backend osrm-extract -p /opt/car.lua /data/belgium-latest.osm.pbf
# sudo apt update
# sudo apt install \
#     build-essential cmake pkg-config libbz2-dev libstxxl-dev libstxxl1v5 \
#     libzip-dev libboost-all-dev lua5.3 liblua5.3-dev libtbb-dev \
#     libprotobuf-dev protobuf-compiler libosmpbf-dev libgdal-dev \
#     libeigen3-dev libspdlog-dev

# git clone https://github.com/Project-OSRM/osrm-backend.git
# cd osrm-backend
# mkdir build && cd build
# cmake ..
# cmake --build .
# sudo cmake --build . --target install

# wget https://download.geofabrik.de/europe/belgium-latest.osm.pbf
# osrm-extract -p /usr/local/share/osrm/profiles/car.lua belgium-latest.osm.pbf
# osrm-partition belgium-latest.osrm
# osrm-customize belgium-latest.osrm

# docker run -t -i -p 5000:5000 -v $(pwd):/data osrm/osrm-backend osrm-routed --algorithm=MLD /data/belgium-latest.osrm

# http://localhost:5000/route/v1/driving/...