Note:
The project in vscode is only for script, everything else should be directly in studio, do not modify default.project.json

Make new weapon (before drawing give player option to choose any weapon in their inventory - make every weapon available for now):

Crossbow (Free):
Ranged. Shoot 12 damage arrow for m1.
Skill 1 “Tatical Retreat”: Jump (can be used as double jump) + boost speed, upon landing, shoot 3 arrows (1 infront, the other 2 is 15 degree from the front one to 2 sides. deals 6 damage each) 
Skill 2 “Bear trap”: Set up a trap that goes invisible after 1 second. (deals 8 damage & stun for 2 seconds)

when chooosing crossbow, player have to draw their own arrow/trap (if they dont draw them game will use the default versions in ReplicatedStorage/Models/Crossbow).

Make status effect service and classes.
Current effects:
+ Speed boost (implement on sword spin and Tatical Retreat)
+ Stun: Unable to move & use skills
+ Burn: max 20 stacks (deal 1 damage every second, reduce 1 burn stack)

Status effect will be displayed in the right side of the screen. 
Effects like stun will also give an indicator above player head for enemies to see. 

