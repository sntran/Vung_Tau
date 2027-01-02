// How a finished surface takes the light, the same in both forms, so that nothing changes when I come near (plan 0040).

// Real metal in a street shows the walls and the road, which are grey. The sky of the game is the only thing that a metal can
// show here, and it is blue (R4): the metal keeps a part of its own grey.
const float METAL_PART = 0.45;
// The dark corners also take a part of the light of the sun.
const float CORNER_LIGHT = 0.35;
