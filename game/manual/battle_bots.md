---
title: Robot fights
chapter: Vehicles
order: 12
find: battle bot fight ring arena club weapon wedge fork lifter disc bar hammer hinge class weight prize ant beetle mantis opponent rival referee armour armor spinner
---
The robot club **The Bent Axle** has its ring in the field, behind the launch pad and a little to the right. Robots push, flip and break each other there, and the winner gets paid.

![](shop:kit_bot)

## Your first fight

- Unpack a **battle bot** from the shelf Battle bots of the shop, or build one of [your own](page:frames)
- Try it outside with the transmitter: W and S drive, A and D turn, Shift gives full power, Space is the weapon
- Carry it to the ring. The scale on the small table says in which class it fights
- Did you wire its board yourself? Then go over it with the Solder tool of the bench first. What is only plugged in shakes out at the first hard blow, and the robot stands still
- Look over the wall and put it onto the floor of the ring with E
- F at the board shows who is here, and what beating them pays. The club lends you a transmitter

| Ant | up to 454 g |
| Beetle | up to 1361 g |
| Mantis | up to 2722 g |

You may fight in a class above yours, but not below.

## Who wins

You lose when your robot can't move for ten seconds, falls into the pit, or gets thrown out of the ring. After two minutes the points decide: 3 for every piece you knock off, 3 for turning the other one over, and 1 for every two seconds that you push it.

F at the board gives up and saves what is left. The first time you lose to somebody still pays $5. After a fight the others need four minutes to repair, and beating them again pays half as much each time.

## Weapons

- A **wedge** gets under others, and then their wheels hang in the air. It has nothing that can break
- A **fork** on a [strong servo](part:servo_big) lifts and tips. Drive it under a side or the back, not against a wedge
- A **disc** or a **bar** on a [weapon motor](part:motor2826) stores what the motor gives it for seconds, and gives it all back in one blow. Your own robot gets the same blow, so screw it on well
- A **hammer** on a [gear motor](part:botmotor) comes down from above, where many have only a thin lid

A lid as high as the wheels lets a robot drive on upside down. W is then still ahead, but A and D are swapped.

## Afterwards

The referee puts the pieces you lost into a bag that hangs on your robot. Take it to the garage, look at it, press F, and click **Repair it**. What is bent can't go back on: the shop has new ones.

## A sketch that helps

The **battle bot with a chip** has a distance sensor in front. You drive, and the sketch [battle_bot](sketch:battle_bot) lifts the fork when something is close enough. The wall of the ring counts too. A robot without a receiver may also fight: then its sketch is all alone.
