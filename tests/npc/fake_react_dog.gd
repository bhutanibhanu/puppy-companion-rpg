## A stand-in for the player's DogController in npc-m4 wiring tests: it only records react(kind) calls.
extends Node

var reacted: Array[String] = []


func react(kind: String) -> bool:
	reacted.append(kind)
	return true
