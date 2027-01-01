class_name FacilityMap
extends RefCounted

# ONE place that describes the facility's layout.

const CELL := 2.0               # size of one map square, in meters
const WALL_H := 3.0             # wall height, in meters

# Every row must have exactly 33 characters.
# #=wall  .=corridor/door gap  D=dorm  K=kitchen  W=warehouse
# H=dining hall  G=garden  T=trial waiting room  E=elevator
# L=laundry  S=stairs
const ROWS := [
	"#################################",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#DDD#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#DDD#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#DDD#",
	"#D###D###D###D###D###D###D###D###",
	"#...............................#",
	"#...............................#",
	"#D###D###D###D###D###D###D###...#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#...#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#...#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#...#",
	"#############################...#",
	"#WWW#KKKKKKKKHHHHHHHHHHHHHHH#...#",
	"#WWW#KKKKKKK#HHHHHHHHHHHHHHH#...#",
	"#WWW#KKKKKKKHHHHHHHHHHHHHHHHH...#",
	"#WWW#########HHHHHHHHHHHHHHHH...#",
	"#WWWWWWWWWWWWHHHHHHHHHHHHHHH#...#",
	"#WWWWWWWWWWW#HHHHHHHHHHHHHHH#...#",
	"#WWWWWWWWWWW#HHHHHHHHHHHHHHH#...#",
	"#W#########################H#...#",
	"#...TTTTTTTT#GGGGGGGGGGGGGGG#...#",
	"#...#TTTTTTT#GGGGGGGGGGGGGGG#...#",
	"#...#########GGGGGGGGGGGGGGGG...#",
	"#.........SS#GGGGGGGGGGGGGGG#...#",
	"#...........#GGGGGGGGGGGGGGG#...#",
	"#...#########GGGGGGGGGGGGGGG#...#",
	"#...#LLLLLLL#GGGGGGGGGGGGGGG#...#",
	"#...#LLLLLLL#GGGGGGGGGGGGGGG#...#",
	"#...#######L#################...#",
	"#...............................#",
	"#...............................#",
	"#################################",
]

# Name shown for each floor type
const AREA_NAMES := {
	".": "Corridor", "D": "Dormitory", "K": "Kitchen", "W": "Warehouse",
	"H": "Dining Hall", "G": "Garden", "T": "Mysterious Room", "L": "Laundry Room", "S": "Stairs",
}
