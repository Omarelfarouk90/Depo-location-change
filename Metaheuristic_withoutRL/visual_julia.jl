# === Metaheuristic/visual_julia.jl ===
using PyCall

function show_antwerp_map()
    py"""
    exec(open("antwerp_map.py").read())
    """
    
    if Sys.iswindows()
        run(`cmd /c start antwerp_map.html`)
    elseif Sys.isapple()
        run(`open antwerp_map.html`)
    else
        run(`xdg-open antwerp_map.html`)
    end
end