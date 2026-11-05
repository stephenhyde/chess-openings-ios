# Chess Openings: Learn & Quiz

Duolingo-style iPhone/iPad app for learning chess openings by name. SwiftUI, iOS 17+.

## Prototype (v0.1)

One unit, **Italian & Ruy López**: 15 openings over 5 lessons plus a unit review.

- Learn cards: the board plays the line, then the name, ECO code and the idea.
- Quizzes: **Name it** (watch the line, pick the name), **Next move** (pick the defining move), **Play it** (make the moves yourself; legal-move dots, a hint arrow after two misses).
- Missed questions come back at the end of the lesson.
- XP, ranks (Pawn → King), daily streak, lesson-complete and streak celebrations, haptics.
- Settings has prototype controls: "Pretend a day has passed" (to try the streak) and "Reset all progress".

No hearts, ads, sounds or analytics yet.

## Layout

- `ChessOpenings/Chess` – board model, legal moves, SAN parsing.
- `ChessOpenings/Content/Openings.json` – the unit and its openings.
- `ChessOpenings/Lesson` – question generation and the lesson state machine.
- `ChessOpenings/Progress` – XP, streak and lesson completion (UserDefaults).
- `ChessOpenings/Views` – SwiftUI screens and the theme.

The Xcode project uses synchronized folders, so new files in these folders are picked up without editing the project.

## Build

```
xcodebuild -project ChessOpenings.xcodeproj -scheme ChessOpenings -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' build
```

Tests: same command with `test -parallel-testing-enabled NO`.

## Credits

Opening names, ECO codes and move orders come from [lichess-org/chess-openings](https://github.com/lichess-org/chess-openings) (CC0, public domain).
