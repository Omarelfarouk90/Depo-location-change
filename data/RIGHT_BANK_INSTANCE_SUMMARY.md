# Instance Modification Summary: Right Bank Locations Only

## Overview
Modified the grocery delivery VRP instance to use **actual locations in Antwerp on one side of the Scheldt river** - specifically the **RIGHT BANK (east side)** where the historic city center is located.

## Changes Made

### 1. Geographic Constraint
- **Old instance**: Included locations on both sides of the Scheldt river
  - Some locations on left bank (Linkeroever) with longitude < 4.40
  - Example: Customer 11 at [4.3700, 51.2100] - "Left Bank"
  - Example: Customer 4 (MAS) at [4.3837, 51.2211] - near river on left side

- **New instance**: ALL locations on right bank (city center side)
  - All customer locations have longitude > 4.40
  - Focuses on the historic city center and eastern districts
  - No river crossings required for deliveries

### 2. Location Selection (Right Bank Only)

#### Depots (2):
- **Depot 0**: Antwerp Central Station [4.402464, 51.219448]
- **Depot 1**: Port of Antwerp [4.421159, 51.221110]

#### Customers (10):
1. **Customer 2**: Rubenshuis (Rubens House) [4.4172, 51.2178]
2. **Customer 3**: Park Spoor Noord [4.4051, 51.2282]
3. **Customer 4**: Rivierenhof Park [4.4699, 51.2093]
4. **Customer 5**: Zurenborg (historic neighborhood) [4.4140, 51.1895]
5. **Customer 6**: Sportpaleis area [4.4350, 51.2300]
6. **Customer 7**: Near Meir shopping street [4.4110, 51.2209]
7. **Customer 8**: Diamond District [4.4205, 51.2165]
8. **Customer 9**: Borgerhout area [4.4290, 51.2245]
9. **Customer 10**: Southern district [4.4158, 51.2120]
10. **Customer 11**: Berchem area [4.4520, 51.2180]

### 3. Distance Calculation Method

#### Real Road Network Distances
The new instance uses **OpenRouteService (ORS) API** to calculate actual road distances:

```python
# Uses ORS Matrix API with 'driving-car' profile
matrix_request = {
    'locations': locations,
    'profile': 'driving-car',
    'metrics': ['distance', 'duration']
}
```

**Benefits**:
- ✓ Real road network distances (not straight-line)
- ✓ Actual driving times based on road conditions
- ✓ Considers one-way streets, barriers, bridges
- ✓ More realistic for urban delivery routing

**Fallback**: If ORS API fails, falls back to Haversine distance calculation

### 4. Files Created/Modified

1. **Generator Script**: 
   - `generate_instance_oneside_rightbank.py` - New script to generate right-bank-only instances

2. **Instance Files**:
   - `Actual_instance_rightbank_only.txt` - New instance file
   - `Actual_instance_oneside.txt` - **Updated** (replaced with right-bank version)
   - `Actual_instance_oneside_BACKUP.txt` - Backup of original file

3. **Visualization**:
   - `visualize_rightbank_locations.py` - Script to visualize locations on map
   - `rightbank_locations_map.html` - Interactive map showing all locations

### 5. Verification Results

```
✓ ALL 10 customers are on the RIGHT BANK (city center side)
✓ Longitude range: 4.40 to 4.47 (all east of river)
✓ Distances from OpenRouteService (actual road network)
✓ No river crossings required
```

## Why This Matters

### Practical Considerations:
1. **Bridge Crossings**: Eliminates need to cross Scheldt bridges
   - Kennedy Tunnel and bridges can have traffic delays
   - Reduces travel time uncertainty

2. **Urban Density**: Right bank has higher customer density
   - Historic city center with more commercial activity
   - Better for grocery delivery logistics

3. **Road Network**: More connected on one side
   - Better routing options
   - Easier to optimize routes

4. **Realistic Scenario**: Common for delivery services
   - Often divide city by river for zone-based delivery
   - Simplifies logistics and fleet management

## Usage

To test the new instance with the solver:

```bash
cd Grocery_vrp_structured
julia main_meta_withoutRL.jl
# Select instance: Actual_instance_oneside.txt
```

To visualize the locations:

```bash
cd data
python3 visualize_rightbank_locations.py
# Opens: rightbank_locations_map.html
```

## Technical Details

### Distance Matrix Format
```
FROM_ID TO_ID DISTANCE TIME
0 1 1.69 6.10
0 2 1.37 5.32
...
```
- DISTANCE: kilometers (actual road distance from ORS)
- TIME: minutes (actual driving time from ORS)

### Coordinate System
- Format: [longitude, latitude]
- CRS: WGS84 (EPSG:4326)
- Area: Antwerp right bank only (lon > 4.40)

## Future Enhancements

Possible extensions:
1. Add more customers in right bank districts
2. Include time-dependent traffic patterns
3. Add delivery zones within right bank
4. Consider parking restrictions in city center

---

**Generated**: January 16, 2026  
**Method**: OpenRouteService API + Custom Python script  
**Verification**: All locations confirmed on right bank via coordinate check
