
# otis-arc

![pixelcat](assets/pixelotis.png)

stereo "tape" delay/looper thing for norns, with [arc](#arc) support.

otis-arc is a fork of [otis](https://github.com/justmat/otis) v2.3 by @justmat. it adds arc control and leaves everything else as in otis.

## install

from the norns command line (`ssh we@norns.local`):

```
git clone https://github.com/chailight/otis-arc.git ~/dust/code/otis-arc
```

then load **otis-arc** from the script menu. to update, run `git pull` in `~/dust/code/otis-arc`.

_nb: saved psets are stored per script folder, so psets from otis (`~/dust/data/otis`) don't appear in otis-arc. copy them to `~/dust/data/otis-arc` and rename `otis-*.pset` to `otis-arc-*.pset` to keep them._

join the conversation at - https://llllllll.co/t/22149

---

there are three pages, _mix_, _play_, and _edit_. navigate with encoder 1. hold key 1 for ALT.

### _mix_

* key 2 = mute L
* key 3 = mute R

* enc 2 = vol L
* enc 3 = vol R
* ALT + enc 2 = pan L
* ALT + enc 3 = pan R

### _play_

* key 2 = flip L
* key 3 = flip R
* ALT + key 2 = skip L
* ALT + key 2 = skip R

* enc 2 = tape speed L
* enc 3 = tape speed R
* ALT + enc 2 = feedback L
* ALT + enc 3 = feedback R

_nb: tape speed behavior by default is free; however, it can be quantized to many different scales via the **parameters** menu._
_skip behavior by default is a loop reset; however, it can be configured to jump to random positions via the **parameters** menu._

### _edit_

* key 2 = rec L on/off
* key 3 = rec R on/off
* ALT + key 2 = clear buffer L
* ALT + key 3 = clear buffer R

* enc 2 = left loop start
* enc 3 = right loop start
* ALT + enc 2 = left loop end
* ALT + enc 3 = right loop end

_nb: turning rec L/R off will hold the buffer, allowing use as a looper._

_nb: on all pages, alt + enc 1 toggles between fine and coarse parameter adjustments. turn enc 1 right for fine, left for coarse._
---

# grid 


![otis](assets/otis21.png)

* L/R loops are laid out identically.
* touch a key inside the "loop position" area to jump to that point in the loop.
* holding the **grid alt** button and touching one of the speed up/down buttons will return speed to 1.
* holding the **grid alt** button and turning enc 2/3 will "slide" your L/R loops around the buffer. 

---

# arc

the arc follows the page selected with enc 1. rings 1 & 2 control the left loop, rings 3 & 4 the right loop.

| page | ring 1 | ring 2 | ring 3 | ring 4 |
|---|---|---|---|---|
| _mix_ | vol L | pan L | vol R | pan R |
| _play_ | tape speed L | feedback L | tape speed R | feedback R |
| _edit_ | loop start L | loop end L | loop start R | loop end R |

* on the _edit_ page, loop points are fine by default (~2 secs per turn). spin a ring fast to move further.
* hold the **arc key** for coarse adjustments on any page.
* hold the **grid alt** button and turn ring 1 or 3 on the _edit_ page to slide the L/R loop around the buffer, keeping its length.

while holding a grid **lfo on** button, the arc controls that lfo (release to go back to the page controls):

* ring 1 = lfo speed (the moving dot shows the lfo's output)
* ring 2 = lfo depth
* ring 3 = lfo offset
* ring 4 = lfo shape

_nb: on the mix and play pages the arc follows the fine/coarse setting (alt + enc 1). so do lfo speed and offset._
_nb: speed rings respect the speed controls setting (free or quantized). if an lfo is patched to speed, the ring adjusts that lfo's offset, as enc 2/3 do on the play page._
_nb: volume can't be changed while a loop is muted, as with enc 2/3._

---

# lfo's

while holding an **lfo on** button you can edit lfo parameters with the norns encoders and keys:
* enc 1: lfo speed/frequency
* enc 2: lfo depth
* enc 3: lfo offset
* key 2/3: set lfo shape

to "patch" an lfo:

* hold an **lfo on** button
* adjust lfo settings
* touch a control

holding the grid alt button and pressing in the lfo section will "un-patch" the lfo.

---

# speed scales

speed scales are collections of 6 speeds that are playable via the grid. adding your own "tunings" is easy.

* connect norns to wifi and launch maiden
* open the ``dust/code/otis-arc/lib`` folder
* open the file named ``spds.lua``

![spds](assets/spds.png)

to add your custom scale, simply:

* add the scale name to the ``spds.names`` table. (it's likely best to avoid spaces and special characters)

![names](assets/names.png)

* add a ``spds.YourNameGoesHere`` table containing six numbers 0-4.

![scales](assets/scales.png)

that's it! you're a musical hacker person now!
 
# parameter details

### l/r loops
* vol - loop volume
* speed - playback and recording speed
* speed slew - the time it takes for your speed to "settle" at its destination speed.
* loop start - start of your loop in seconds
* loop end - end of your loop in seconds
* feedback - how much of your overwritten material should stick around? 1 is all, 0 is none.
* rec - enable/disable recording
* pan - stereo posistion
* pan slew - time it takes for your pan position to "settle" at its destination position.

### engine
* sample rate
* bit depth
* saturation - tape style saturation amount
* crossover - crossover frequency for the effect filters
* tone
* noise - tape hiss amount

### config
* skip controls - whether skip jumps back to the start of your loop, or to a random position
* speed scale - set your speed scale/quantizing
* audio routing - set the signal flow. default is input + softcut -> engine.

### modulation
* lfo target - select parameter to modulate
* lfo shape - sine, square, or sample and hold
* lfo depth - amount of modulation
* offset - lfo offset amount
* lfo freq - lfo speed
* lfo - lfo on/off toggle
