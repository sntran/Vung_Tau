"""PT-85 rides with 3 frames each second, and the page gets a touch some frames
late. The scooter must stay on its line: before 2026-12-26 it went from one side
of Ba Cu to the other (7 m from the line), up to a tree and over a median."""
import json
import pathlib
import subprocess

MODULE = pathlib.Path(__file__).resolve().parents[1] / "pt85.js"

# A ride of 300 m on a road with bends, from a place 3 m beside its line. The
# numbers of the scooter are those of scripts/scooter_motion.gd. "late" is the
# number of frames between a touch and the frame that uses it. The result is the
# largest distance from the line after the first 60 m.
RIDE = """
const { stickFor } = require(MODULE);
const route = [];
for (let s = 0; s <= 400; s += 4) route.push({ x: s, z: 12 * Math.sin(s / 45) });
function ride(frameS, late) {
  const p = { x: 0, z: 3, heading: -105, speed: 0, steer: 0 };
  const touches = [];
  let shown = null, seen = null, before = null, stepS = 0, seenAt = 0, wait = 0, poll = 0, t = 0, ridden = 0, most = 0;
  let stick = { side: 0, up: 0 };
  while (ridden < 300 && t < 200) {
    touches.push(stick);
    const use = touches[Math.max(0, touches.length - 1 - late)];
    for (let k = 0; k < Math.round(frameS * 60); k++) {
      const dt = 1 / 60, wanted = use.up * 40 / 3.6;
      p.speed = p.speed < wanted ? Math.min(p.speed + 40 / 3.6 / 8 * dt, wanted) : Math.max(p.speed - 1.5 * dt, wanted);
      const most = p.speed < 0.01 ? 35 : Math.min(35, Math.atan(3.5 * 1.255 / p.speed ** 2) * 180 / Math.PI);
      p.steer += Math.max(-90 * dt, Math.min(90 * dt, use.side * most - p.steer));
      p.steer = Math.max(-most, Math.min(most, p.steer));
      p.heading -= p.speed * Math.tan(p.steer * Math.PI / 180) / 1.255 * 180 / Math.PI * dt;
      const h = p.heading * Math.PI / 180;
      p.x -= Math.sin(h) * p.speed * dt;
      p.z -= Math.cos(h) * p.speed * dt;
      ridden += p.speed * dt;
    }
    t += frameS;
    wait -= frameS;
    if (wait <= 0) { wait = 0.25; shown = { x: p.x, z: p.z, heading: p.heading, speedKmh: p.speed * 3.6 }; }
    for (; poll < t; poll += 0.17) {
      if (!shown) continue;
      if (seen !== shown) { before = seen; stepS = poll - seenAt; seenAt = poll; seen = shown; }
      stick = stickFor(route, seen, before, stepS, Math.min(1, poll - seenAt + stepS));
    }
    if (ridden > 60) most = Math.max(most, Math.min(...route.map((r) => Math.hypot(r.x - p.x, r.z - p.z))));
  }
  return { most, ridden };
}
console.log(JSON.stringify(ride(FRAME, LATE)));
"""


def ride(frame_s, late):
    script = RIDE.replace("MODULE", json.dumps(str(MODULE))).replace("FRAME", str(frame_s)).replace("LATE", str(late))
    return json.loads(subprocess.run(["node", "-e", script], check=True, capture_output=True, text=True).stdout)


def test_the_ride_stays_on_its_line_with_long_frames():
    for frame_s, late in [(0.05, 1), (0.15, 3), (0.3, 1), (0.3, 3)]:
        result = ride(frame_s, late)
        assert result["ridden"] >= 300, (frame_s, late, result)
        # The points of the line are 4 m apart: up to 2 m of this distance is along the line.
        assert result["most"] < 3.0, (frame_s, late, result)
