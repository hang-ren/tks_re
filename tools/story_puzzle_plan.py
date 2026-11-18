#!/usr/bin/env python3
"""Plan legal Type1 puzzle clicks without connecting to or changing the game."""

from __future__ import annotations

import argparse
from collections import deque
import json

# Type1.gd initialize(): one 2x2, four verticals, one horizontal, four singles.
SIZES = ((2, 2), (1, 2), (1, 2), (2, 1), (1, 2),
         (1, 2), (1, 1), (1, 1), (1, 1), (1, 1))
INITIAL = (1, 0, 3, 9, 8, 11, 13, 14, 16, 19)
DIRECTIONS = ((0, -1), (0, 1), (-1, 0), (1, 0))
GROUPS = ((1, 2, 4, 5), (6, 7, 8, 9))
# MinigameUI Panel(10,8) + Type1(33,61), in the 640x480 viewport.
ORIGIN = (43, 69)
CELL = (62, 67)


def footprint(position: int, size: tuple[int, int]) -> int:
    x, y = position % 4, position // 4
    width, height = size
    if x + width > 4 or y + height > 5 or position < 0:
        raise ValueError("Piece is outside the 4x5 board.")
    return sum(1 << ((y + dy) * 4 + x + dx)
               for dy in range(height) for dx in range(width))


def validate(state: tuple[int, ...]) -> None:
    if len(state) != len(SIZES) or any(type(value) is not int for value in state):
        raise ValueError("Provide ten integer top-left cell indices, in Type1 piece order.")
    occupied = 0
    for position, size in zip(state, SIZES):
        cells = footprint(position, size)
        if occupied & cells:
            raise ValueError("Pieces overlap.")
        occupied |= cells


def canonical(state: tuple[int, ...]) -> tuple[int, ...]:
    # Exchanging identical pieces does not change reachability.
    return (state[0], state[3],
            *(value for group in GROUPS for value in sorted(state[i] for i in group)))


def transitions(state: tuple[int, ...]):
    masks = [footprint(position, size) for position, size in zip(state, SIZES)]
    occupied = 0
    for mask in masks:
        occupied |= mask
    for piece, (position, size) in enumerate(zip(state, SIZES)):
        x, y = position % 4, position // 4
        width, height = size
        for dx, dy in DIRECTIONS:
            nx, ny = x + dx, y + dy
            if nx < 0 or ny < 0 or nx + width > 4 or ny + height > 5:
                continue
            destination = ny * 4 + nx
            mask = footprint(destination, size)
            if mask & (occupied ^ masks[piece]):
                continue
            successor = list(state)
            successor[piece] = destination
            yield tuple(successor), piece, (dx, dy)


def solve(initial: tuple[int, ...]) -> tuple[list[dict], int]:
    validate(initial)
    start = canonical(initial)
    queue = deque([(initial, start)])
    previous: dict[tuple[int, ...], tuple | None] = {start: None}
    found = None
    while queue:
        state, key = queue.popleft()
        if state[0] == 13:
            found = key
            break
        for successor, piece, direction in transitions(state):
            next_key = canonical(successor)
            if next_key in previous:
                continue
            previous[next_key] = (key, state, successor, piece, direction)
            queue.append((successor, next_key))
    if found is None:
        raise ValueError("No legal one-cell solution exists from this board.")
    steps = []
    while previous[found] is not None:
        parent, before, after, piece, direction = previous[found]
        steps.append(click_step(before, after, piece, direction))
        found = parent
    steps.reverse()
    verify(initial, steps)
    return steps, len(previous)


def center(cell: int) -> list[float]:
    return [ORIGIN[0] + (cell % 4 + 0.5) * CELL[0],
            ORIGIN[1] + (cell // 4 + 0.5) * CELL[1]]


def click_step(before: tuple[int, ...], after: tuple[int, ...],
               piece: int, direction: tuple[int, int]) -> dict:
    entered = footprint(after[piece], SIZES[piece]) & ~footprint(before[piece], SIZES[piece])
    target = (entered & -entered).bit_length() - 1
    return {"piece": piece, "direction": list(direction), "before": list(before),
            "after": list(after), "select_cell": before[piece], "target_cell": target,
            "clicks": [center(before[piece]), center(target)]}


def verify(initial: tuple[int, ...], steps: list[dict]) -> None:
    state = initial
    for step in steps:
        if tuple(step["before"]) != state:
            raise ValueError("Plan is discontinuous.")
        piece = step["piece"]
        direction = tuple(step["direction"])
        after = tuple(step["after"])
        if not any(next_state == after and index == piece and move == direction
                   for next_state, index, move in transitions(state)):
            raise ValueError("Plan attempts an illegal move.")
        occupied = 0
        for position, size in zip(state, SIZES):
            occupied |= footprint(position, size)
        target = step["target_cell"]
        if occupied & (1 << target) or step["select_cell"] != state[piece]:
            raise ValueError("Click does not select a piece and then an empty cell.")
        width, height = SIZES[piece]
        dx = target % 4 + 0.5 - (state[piece] % 4 + width * 0.5)
        dy = target // 4 + 0.5 - (state[piece] // 4 + height * 0.5)
        click_direction = ((1 if dx > 0 else -1), 0) if abs(dx) > abs(dy) else (
            0, (1 if dy > 0 else -1))
        if click_direction != direction:
            raise ValueError("The game's click direction would differ from the planned move.")
        state = after
    if state[0] != 13:
        raise ValueError("Plan does not put the large block at (1,3).")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pieces", help="JSON list of ten top-left cell indices; default is the initial board.")
    parser.add_argument("--summary", action="store_true", help="Print only validation and plan size.")
    args = parser.parse_args()
    initial = tuple(json.loads(args.pieces)) if args.pieces else INITIAL
    steps, visited = solve(initial)
    result = {"puzzle": "Type1", "validated": True, "moves": len(steps),
              "clicks": len(steps) * 2, "visited": visited, "initial": list(initial),
              "origin": list(ORIGIN), "cell_size": list(CELL),
              "warning": "Plan only. Confirm the live board and viewport before GUI input."}
    if not args.summary:
        result["steps"] = steps
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
