"""
Quick visualization script - automatically visualizes the latest Julia solver results
Usage: python quick_visualize.py [instance_file] [solution_json]
"""

import sys
from pathlib import Path
from visualize_vrp_solution import VRPVisualizer

def quick_visualize(instance_file=None, solution_json=None):
    """
    Quickly visualize VRP solution
    
    Args:
        instance_file: Path to instance data file (default: Actual_instance_oneside.txt
        solution_json: Path to solution JSON file (default: solution_output.json)
    """
    base_dir = Path(__file__).parent.parent
    
    # Set default paths
    if instance_file is None:
        instance_file = base_dir / "data" / "Actual_instance_oneside.txt"
    else:
        instance_file = Path(instance_file)
    
    if solution_json is None:
        solution_json = base_dir / "solution_output.json"
    else:
        solution_json = Path(solution_json)
    
    # Check files exist
    if not instance_file.exists():
        print(f"❌ Error: Instance file not found: {instance_file}")
        print("\nPlease specify the correct instance file:")
        print(f"  python {Path(__file__).name} <instance_file> [solution_json]")
        return False
    
    if not solution_json.exists():
        print(f"❌ Error: Solution file not found: {solution_json}")
        print("\n📋 Please run the Julia solver first to generate the solution:")
        print("  julia main_meta_withoutRL.jl")
        return False
    
    print("🗺️  VRP Solution Visualizer")
    print("=" * 50)
    print(f"📂 Instance: {instance_file.name}")
    print(f"📊 Solution: {solution_json.name}")
    print()
    
    # Create visualizer and parse data
    viz = VRPVisualizer(instance_file)
    viz.parse_instance_file()
    
    # Parse solution
    if not viz.parse_solution_from_json(solution_json):
        print("❌ Failed to parse solution")
        return False
    
    # Create map
    output_file = f"vrp_map_{instance_file.stem}.html"
    viz.create_map(output_file)
    
    print("\n✅ Visualization complete!")
    print(f"📍 Open '{output_file}' in your browser to view the routes")
    
    return True


if __name__ == "__main__":
    # Parse command line arguments
    instance_file = sys.argv[1] if len(sys.argv) > 1 else None
    solution_json = sys.argv[2] if len(sys.argv) > 2 else None
    
    success = quick_visualize(instance_file, solution_json)
    sys.exit(0 if success else 1)

ors_route = client.directions(
    coordinates=route_coords,
    profile='driving-car',
    format='geojson',
    radiuses=[5000] * len(route_coords)  # 5km search radius for each point
)
