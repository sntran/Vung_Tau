class_name BoidsNeighbor
extends RefCounted
## Plan 0032, D2 (way B): a neighbor of a boid, as boids_space of the library
## boids gives it: the id, the position, the velocity, the group, the data
## and the body of the other boid, its offset from the boid, and the
## distance.

var id: Variant
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var group: StringName = &"default"
var data: Variant
var offset := Vector2.ZERO
var dist := 0.0
## The body of the other boid, or null for a point.
var body: BoidsBody
