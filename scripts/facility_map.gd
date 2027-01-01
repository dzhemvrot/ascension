class_name FacilityMap
extends RefCounted

# ONE place that describes the facility's layout.
# Rows may have different lengths; the map builder and map UI use each row's
# actual width. The layout below follows the first-floor reference plan.

const CELL := 2.0
const WALL_H := 3.0

# #=wall .=hallway D=dorm b=private dorm bathroom
# K=kitchen W=storehouse H=dining hall G=garden
# B=library C=communal WC I=infirmary O=lounge
# T=trial waiting chamber E=elevator L=laundry S=stairs
const ROWS := [
	"#############################################",
	"#################################  ##########",
	"##DD##DD##DD##DD##DD##DD##DD##DD#  #BBBBBBB##",
	"##DD##DD##DD##DD##DD##DD##DD##DD#  #BBBBBBB##",
	"##bb##bb##bb##bb##bb##bb##bb##bb#  #BBBBBBB##",
	"##.###.###.###.###.###.###.###.##  #BBBBBBB##",
	"#                            ......#BBBBBBB##",
	"##.###.###.###.###.###.###.##......#BBBBBBB##",
	"##DD##DD##DD##DD##DD##DD##DD#......#BBBBBBB##",
	"##DD##DD##DD##DD##DD##DD##DD#......#BBBBBBB##",
	"##bb##bb##bb##bb##bb##bb##bb#......#BBBBBBB##",
	"#############################......#BBBBBBB##",
	"#....#########################.....#BBBBBBB##",
	"#....#KKKKKKK##HHHHHHHHHHHHHH#.....####.#####",
	"#....#KKKKKKK.#HHHHHHHHHHHHHH#.....##########",
	"#....#KKKKKKK##HHHHHHHHHHHHHH#.....#CCC CCC##",
	"#....#########.HHHHHHHHHHHHHH#......CCC CCC##",
	"#....         .HHHHHHHHHHHHHH#.....#CCC CCC##",
	"#....#########.HHHHHHHHHHHHHH#.....##########",
	"#....WWWWWWWW#.HHHHHHHHHHHHHH#.....         #",
	"#....WWWWWWWW#.HHHHHHHHHHHHHH#.....##########",
	"#....WWWWWWWW..###############.....#IIIIIII##",
	"#....WWWWWWWW#########.#######.....#IIIIIII##",
	"#....WWWWWWWW##GGGGGGGGGGGGGG#......IIIIIII##",
	"#....##########GGGGGGGGGGGGGG#.....#IIIIIII##",
	"#....#########.#GGGGGGGGGGGGG#.....#IIIIIII##",
	"#....#TTTTTT.#E#GGGGGGGGGGGGG#.....##########",
	"#....#TTTTTT##E#GGGGGGGGGGGGG#.....##########",
	"#....#########S#GGGGGGGGGGGGG#.....#OOOOOOO##",
	"#....####.#####GGGGGGGGGGGGGG#......OOOOOOO##",
	"#....#LLLLLLL#################.....#OOOOOOO##",
	"#...........................................#",
	"#############################################"
]

const AREA_NAMES := {
	".": "Corridor",
	"D": "Dormitory",
	"b": "Dormitory Bathroom",
	"K": "Kitchen",
	"W": "Storehouse",
	"H": "Dining Hall",
	"G": "Garden",
	"B": "Library",
	"C": "Communal WC",
	"I": "Infirmary",
	"O": "Lounge",
	"T": "Trial Waiting Chamber",
	"E": "Elevator",
	"L": "Laundry Room",
	"S": "Stairs",
}
