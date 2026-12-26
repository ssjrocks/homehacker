// The edges that it was shown: the first is the lawn, and every other one is a flower bed or a tree.
// Each is a row of places, some 20 cm apart. They stay in memory when the power is off.
//
//   startEdge()            begins a new one
//   addToEdge(x, y)        writes down where it is, when it has moved on
//   finishEdge()           closes and keeps it. false when it was too small
//   lawnKnown()            whether there is a lawn
//   edges, edgeLength(e), edgePlace(e, i), edgeStart(e)
//   isInside(e, place)

#pragma once
#include "position.h"

const int MOST_PLACES = 1500, MOST_EDGES = 20;

struct SmallPlace { int16_t x, y; };          // in centimetres, to save memory
SmallPlace places[MOST_PLACES];
int16_t ends[MOST_EDGES];                     // where the places of each edge end
int edges = 0;
int count = 0;                                // how many places there are, with the edge it is learning

bool lawnKnown() { return edges > 0; }
int edgeFirst(int e) { return e == 0 ? 0 : ends[e - 1]; }
int edgeLength(int e) { return ends[e] - edgeFirst(e); }

Place edgePlace(int e, int i) {
  SmallPlace p = places[edgeFirst(e) + i % edgeLength(e)];
  return {p.x / 100.0f, p.y / 100.0f};
}

Place edgeStart(int e) { return edgePlace(e, 0); }

// Looks east from the place, and counts how often the edge is crossed. Inside, that is an odd number.
bool isInside(int e, Place p) {
  bool inside = false;
  int n = edgeLength(e);
  SmallPlace *all = places + edgeFirst(e);
  int x = p.x * 100, y = p.y * 100;
  for (int i = 0; i < n; i++) {
    SmallPlace a = all[i], b = all[(i + 1) % n];
    if ((a.y > y) == (b.y > y)) continue;
    if (x < a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y)) inside = !inside;
  }
  return inside;
}

void loadLawn() {
  edges = memory.getBytes("ends", ends, sizeof(ends)) / sizeof(ends[0]);
  memory.getBytes("places", places, sizeof(places));
  count = edges ? ends[edges - 1] : 0;
}

void startEdge() {
  if (edges == MOST_EDGES) edges--;
  count = edges ? ends[edges - 1] : 0;
}

void addToEdge(float x, float y) {
  int first = edges ? ends[edges - 1] : 0;
  SmallPlace p = {(int16_t)lroundf(x * 100), (int16_t)lroundf(y * 100)};
  bool moved = count == first || hypot(p.x - places[count - 1].x, p.y - places[count - 1].y) >= 20;
  if (moved && count < MOST_PLACES) places[count++] = p;
}

bool finishEdge() {
  int first = edges ? ends[edges - 1] : 0, n = count - first;
  if (n < 8) return false;
  ends[edges++] = count;
  Place middle = {0, 0};
  for (int i = 0; i < n; i++) {
    middle.x += edgePlace(edges - 1, i).x / n;
    middle.y += edgePlace(edges - 1, i).y / n;
  }
  // Around something in the lawn, or around another lawn?
  if (edges > 1 && !isInside(0, middle)) {
    memmove(places, places + first, n * sizeof(places[0]));
    ends[0] = count = n;
    edges = 1;
  }
  memory.putBytes("ends", ends, edges * sizeof(ends[0]));
  memory.putBytes("places", places, count * sizeof(places[0]));
  Serial.printf("%s, %d places\n", edges == 1 ? "A lawn" : "A bed", n);
  return true;
}
