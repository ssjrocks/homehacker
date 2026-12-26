// The lawn drawn on squared paper. One square is as wide as a lane, and each is OUTSIDE, GRASS, MOWN
// or BLOCKED. The mower only goes from square to square, so it finds its way around everything.
//
//   makePaper(lane)               draws the lawn that it learned
//   markMown(place)               it was here
//   markBlocked(place, size)      something stands here
//   findLane(place, from, to)     the nearest lane that still has grass. false when there is none
//   nextStep(place, goal, next)   how far it can go straight on, on the way to the goal. false when
//                                 it is there, or when there is no way

#pragma once
#include "lawn_map.h"

enum : uint8_t { OUTSIDE, GRASS, MOWN, BLOCKED };

const int MOST_SQUARES = 9000;
uint8_t paper[MOST_SQUARES];
uint16_t cameFrom[MOST_SQUARES], queue[MOST_SQUARES];
int columns = 0, rows = 0;
float square;                                 // metres
Place corner;                                 // of the paper
float across;                                 // which way its lanes go, in degrees

bool begun = false;                           // whether it has been to its first lane

// From places on the lawn to places on the paper, which is turned so that the lanes run along the way
// you first drove when you showed it the lawn.
Place onPaper(Place p) {
  float s = sinf(radians(across)), c = cosf(radians(across));
  return {p.x * s + p.y * c, p.y * s - p.x * c};
}

Place onLawn(Place q) {
  float s = sinf(radians(across)), c = cosf(radians(across));
  return {q.x * s - q.y * c, q.x * c + q.y * s};
}

int squareAt(Place p) {
  Place q = onPaper(p);
  int c = floorf((q.x - corner.x) / square), r = floorf((q.y - corner.y) / square);
  return c < 0 || r < 0 || c >= columns || r >= rows ? -1 : r * columns + c;
}

Place middleOf(int s) {
  return onLawn({corner.x + (s % columns + 0.5f) * square, corner.y + (s / columns + 0.5f) * square});
}

bool isBlocked(Place p) { return squareAt(p) >= 0 && paper[squareAt(p)] == BLOCKED; }
bool isFree(int s) { return s >= 0 && (paper[s] == GRASS || paper[s] == MOWN); }

void makePaper(float lane) {
  square = lane;
  begun = false;
  across = direction(edgePlace(0, 0), edgePlace(0, 8));
  corner = {1e6, 1e6};                        // it gets one square more on every side
  Place end = {-1e6, -1e6};
  for (int i = 0; i < edgeLength(0); i++) {
    Place q = onPaper(edgePlace(0, i));
    corner = {min(corner.x, q.x), min(corner.y, q.y)};
    end = {max(end.x, q.x), max(end.y, q.y)};
  }
  corner = {corner.x - square, corner.y - square};
  columns = (end.x - corner.x) / square + 2;
  rows = (end.y - corner.y) / square + 2;
  if (columns * rows > MOST_SQUARES) {
    Serial.println("This lawn is too large for my memory");
    rows = MOST_SQUARES / columns;
  }
  for (int s = 0; s < columns * rows; s++) {
    Place p = middleOf(s);
    paper[s] = isInside(0, p) ? GRASS : OUTSIDE;
    for (int e = 1; e < edges; e++) {
      if (isInside(e, p)) paper[s] = OUTSIDE;
    }
  }
}

void markMown(Place p) {
  int s = squareAt(p);
  if (s >= 0 && paper[s] == GRASS && distance(p, middleOf(s)) < square * 0.45f) paper[s] = MOWN;
}

void markBlocked(Place p, float size) {
  for (int s = 0; s < columns * rows; s++) {
    if (distance(p, middleOf(s)) < size) paper[s] = BLOCKED;
  }
}

int nearestFree(Place p) {
  if (isFree(squareAt(p))) return squareAt(p);
  int best = -1;
  for (int s = 0; s < columns * rows; s++) {
    if (isFree(s) && (best < 0 || distance(p, middleOf(s)) < distance(p, middleOf(best)))) best = s;
  }
  return best;
}

// Spreads out from a square to its neighbours, then to theirs, and so on, like water. Each square
// remembers where the water came from. Stops at `goal`, or at the first grass when goal is -1.
int spread(int start, int goal) {
  memset(cameFrom, 0xFF, sizeof(cameFrom));
  int first = 0, last = 0;
  queue[last++] = start;
  cameFrom[start] = start;
  while (first < last) {
    int s = queue[first++];
    if (goal < 0 ? paper[s] == GRASS : s == goal) return s;
    int c = s % columns, r = s / columns;
    int next[] = {c > 0 ? s - 1 : -1, c < columns - 1 ? s + 1 : -1, r > 0 ? s - columns : -1, r < rows - 1 ? s + columns : -1};
    for (int n : next) {
      if (isFree(n) && cameFrom[n] == 0xFFFF) {
        cameFrom[n] = s;
        queue[last++] = n;
      }
    }
  }
  return -1;
}

bool findLane(Place p, Place &from, Place &to) {
  int start = nearestFree(p);
  if (start < 0) return false;
  int s = spread(start, -1);
  if (!begun) {                               // the first lane is one at the side
    for (int i = 0; i < columns * rows && !begun; i++) {
      if (paper[i] == GRASS) {
        s = i;
        begun = true;
      }
    }
  }
  if (s < 0) return false;
  int a = s, b = s;                           // both ends of the lane
  while (a % columns > 0 && paper[a - 1] == GRASS) a--;
  while (b % columns < columns - 1 && paper[b + 1] == GRASS) b++;
  if (distance(p, middleOf(b)) < distance(p, middleOf(a))) {
    int c = a;
    a = b;
    b = c;
  }
  from = middleOf(a);
  to = middleOf(b);
  return true;
}

// Whether all squares on the straight way there are free.
bool canSee(int a, int b) {
  Place p = middleOf(a), q = middleOf(b);
  int steps = distance(p, q) / 0.05f + 1;
  for (int i = 0; i <= steps; i++) {
    float t = (float)i / steps;
    if (!isFree(squareAt({p.x + (q.x - p.x) * t, p.y + (q.y - p.y) * t}))) return false;
  }
  return true;
}

bool nextStep(Place p, Place goal, Place &next) {
  int start = nearestFree(p), end = nearestFree(goal);
  if (start < 0) return false;
  if (start == end) {
    paper[end] = MOWN;
    if (distance(p, middleOf(end)) < 0.09f) return false;
    next = middleOf(end);
    return true;
  }
  if (spread(start, end) < 0) {               // no way leads there
    paper[end] = BLOCKED;
    return false;
  }
  int s = end;
  while (s != start && !canSee(start, s)) s = cameFrom[s];
  next = middleOf(s);
  return true;
}
