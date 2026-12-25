class_name Job
extends Node3D
## One kind of work for one neighbour. Another kind is one more file that extends this one, and one line in
## Neighbourhood.KINDS. Everybody that `people` names gets a copy of their own, for as long as the game runs.
##
## The node stands where that neighbour's house does and is turned like it: the house reaches from -5 to 5 along x
## and from -4 to 4 along z, and z goes on from its front door out into the garden. What a job adds as children has
## its place there. Whatever isn't asked for below a job does by itself: _process and _physics_process work as usual.

var hood: Neighbourhood
var who := ""  ## of Neighbourhood.PEOPLE
var on := false  ## the player has said yes to it
var done := 0  ## how often it was paid
var rest := 0.0  ## seconds until they have it to offer again


## Who has such work. Called on the script, not on a copy.
static func people() -> Array:
	return []


## Its name in the save file. Never change it once it was released.
func key() -> String:
	return ""


func title() -> String:
	return ""


## What the neighbour says about it, on the page and at the door.
func ask() -> String:
	return ""


## Dollars for work without a flaw.
func pays() -> float:
	return 10.0


## Puts what it needs into the world. Saved things come after this.
func build() -> void:
	pass


## True when the neighbour has it to offer now.
func offered() -> bool:
	return rest <= 0.0


## The player said yes.
func begin() -> void:
	pass


## How it stands and what to do next, for the page.
func how() -> String:
	return ""


## What the neighbour thinks of the work when the player comes to the door:
##   {"wait": why there is nothing to look at yet}
## or {"share": how good it is from 0 to 1, "says": what they say to it}, and if need be
##   "sure": a question first, for work that is only half done
##   "mood": how much better or worse they feel, else it follows from the share
##   "bad" or "good": [a short name, what they will remember], see Neighbourhood.remember
func judge() -> Dictionary:
	return {"wait": "There is nothing to see yet."}


## Paid, or given back. `rest` says when they need it again.
func end() -> void:
	pass


## What to remember, in types that JSON knows. on, done and rest are saved for you.
func to_save() -> Variant:
	return null


func from_save(_d: Variant) -> void:
	pass


## Things of its own that a player can carry, always in the same order.
func things() -> Array:
	return []


func me() -> Dictionary:
	return Neighbourhood.PEOPLE[who]
