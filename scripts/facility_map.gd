class_name FacilityMap
extends RefCounted

# ONE place that describes the facility's layout.

const CELL := 2.0               # size of one map square, in meters
const WALL_H := 3.0             # wall height, in meters

# Every row must have exactly 43 characters.
# #=wall  .=corridor/door gap  = floor-to-ceiling window  D=dorm  K=kitchen  W=warehouse
# H=dining hall  G=garden  T=trial waiting room  E=elevator
# L=laundry  S=stairs  Y=library  M/F=communal bathrooms  I=infirmary  O=lounge
const ROWS := [
	"###########################################",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#DDD#YYYYYYYYY#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#DDD#YYYYYYYYY#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#DDD#YYYYYYYYY#",
	"#D###D###D###D###D###D###D###D###YYYYYYYYY#",
	"#...............................#YYYYYYYYY#",
	"#...............................#YYYYYYYYY#",
	"#D###D###D###D###D###D###D###...#YYYYYYYYY#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#...#YYYYYYYYY#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#...#YYYYYYYYY#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#...#YYYYYYYYY#",
	"#############################...#YYYYYYYYY#",
	"#WWW#KKKKKKKKHHHHHHHHHHHHHHH#...YYYYYYYYYY#",
	"#WWW#KKKKKKK#HHHHHHHHHHHHHHH#...YYYYYYYYYY#",
	"#WWW#KKKKKKK#HHHHHHHHHHHHHHHH...###########",
	"#WWW#########HHHHHHHHHHHHHHHH...#MMMM#FFFF#",
	"#WWWWWWWWWWWWHHHHHHHHHHHHHHH#...#MMMM#FFFF#",
	"#WWWWWWWWWWW#HHHHHHHHHHHHHHH#...####M####F#",
	"#WWWWWWWWWWW#HHHHHHHHHHHHHHH#.............#",
	"#W#########################H#.............#",
	"#...TTTTTTTT#GGGGGGGGGGGGGGG#...###########",
	"#...#TTTTTTT#GGGGGGGGGGGGGGG#...#IIIIIIIII#",
	"#...#########GGGGGGGGGGGGGGG#...#IIIIIIIII#",
	"#.........SS#GGGGGGGGGGGGGGGG...IIIIIIIIII#",
	"#...........#GGGGGGGGGGGGGGGG...IIIIIIIIII#",
	"#...#########GGGGGGGGGGGGGGG#...#IIIIIIIII#",
	"#...#LLLLLLL#GGGGGGGGGGGGGGG#...###########",
	"#...#LLLLLLL#GGGGGGGGGGGGGGG#...#OOOOOOOOO#",
	"#...#######L####=###=###=####...OOOOOOOOOO#",
	"#...............................OOOOOOOOOO#",
	"#...............................#OOOOOOOOO#",
	"###########################################",
]

# Name shown for each floor type
const AREA_NAMES := {
	".": "Corridor", "D": "Dormitory", "K": "Kitchen", "W": "Warehouse",
	"H": "Dining Hall", "G": "Garden", "T": "Mysterious Room", "L": "Laundry Room", "S": "Stairs",
	"Y": "Library", "M": "Men\u0027s Communal Bathroom", "F": "Women\u0027s Communal Bathroom", "I": "Infirmary", "O": "Lounge",
}
