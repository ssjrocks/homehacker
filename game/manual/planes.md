---
title: Planes
chapter: Vehicles
order: 16
find: plane airplane aircraft wing fly glide aileron elevator rudder autopilot stall balance runway gravel track
---
A plane flies because its wing pushes air down, and for that it has to move. A drone can stand still in the air, a plane can't. But it needs much less power, and with the motor off it still glides.

![](shop:kit_plane)

## The first flight

- Press F on the box, carry the plane to the **gravel track** in the field behind the launch pad, and put it down with E so that the track lies ahead of it. It looks the way you look
- Stand behind it, not next to it: the wing is 1.2 m wide
- Take the transmitter and press F. Hold W for full power. The power stays where you leave it
- After about 15 m hold the **Down** arrow for a moment: that pulls the nose up, and it takes off
- Left and Right lean it, and leaning is what makes it turn. In a turn it needs a little Down
- To land, take the power away with S and let it glide. Pull the nose up just above the ground
- A and D move the rudder, and steer on the ground. C looks from behind the plane

Give it room to climb before you try turns. Too much Down and it gets slow, then the wing stops carrying: it **stalls** and drops. Let go of Down, give it power, and it flies again.

The track is short. Behind it the farmer lets a real runway: see [The airfield](page:airfield).

## The plane with an autopilot

It has an ESP32-C3 between the receiver and the servos. Upload the sketch [plane](sketch:plane) while it stands still next to the laptop, then carry it out.

- Now the arrows say how far it should lean and how high the nose should point. Let go, and it levels itself
- **Space** switches the autopilot on: it circles at its height, by itself. Space again gives it back to you
- It does the same when you switch the transmitter off in the air. The wind slowly carries its circles away, so don't wait too long

## Build your own

| Wing | carries it. Its two flaps move against each other and lean the plane |
| Tailplane | keeps the nose level. Its flap moves the nose up and down |
| Fin | keeps it straight. Its flap is the rudder |
| Motor mount | goes on the end of the 700 mm tube, for the [motor](part:motor2212) |

- Click the wing, the tailplane and the fin and choose the servo that moves each. If a flap goes the wrong way, choose the other direction there
- **Balance** decides whether it flies at all. The weight has to be a quarter of the way back on the wing. The frame editor tells you how far off it is: move the battery until it says Balanced
- **Build one...** in the frame editor puts the whole plane together from your drawers

## When it doesn't fly well

| It won't take off | full power, more run-up, and pull with Down |
| It rears up and falls | it is tail-heavy: battery forward |
| It dives | it is nose-heavy: battery back |
| It leans by itself | a little is normal, the motor's turning does that. Steer against it |
