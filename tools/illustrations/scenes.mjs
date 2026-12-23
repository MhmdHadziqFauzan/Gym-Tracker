// One scene per exercise code (001-069). Each returns the SVG body (512x512, floor at y≈440).
// Scenes are grouped by equipment in scenes-*.mjs.
import { cableScenes } from './scenes-cable.mjs';
import { machineScenes } from './scenes-machines.mjs';
import { freeScenes } from './scenes-free.mjs';
import { legScenes } from './scenes-legs.mjs';

export const scenes = { ...cableScenes, ...machineScenes, ...freeScenes, ...legScenes };
