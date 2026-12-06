<!-- markdownlint-configure-file { "MD024": { "siblings_only": true } } -->

# Changelog

Every notable change to I Can Code. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Changed

- Updated the code libraries the app is built on, for their latest fixes.

### Fixed

- The app could freeze or crash while drawing text in browsers that run its WebAssembly version.

## [0.19.1] - 2026-12-05

### Fixed

- The code editor no longer runs into an error when you click in it after switching between light and dark mode.

## [0.19.0] - 2026-12-05

### Added

- This list of changes. After an update, an icon with a red dot beside the settings cog shows what is new since your
  last visit. The settings menu opens the full list at any time.

### Changed

- The code editor has its roomier line spacing back. Version 0.18.0 had to squeeze the lines to keep the line numbers
  next to them, and that is no longer needed.
- Updated the code libraries the app is built on, for their latest fixes.

## [0.18.2] - 2026-11-12

### Changed

- Firefox and Safari now also run the WebAssembly version of the app, which is faster.
- The small Linux computer behind the Tkinter page is rebuilt with the latest updates of Alpine Linux 3.24.4.

## [0.18.1] - 2026-11-12

### Changed

- The app runs faster in Chrome, Edge and other browsers built on Chrome. It now also comes as WebAssembly, a format
  browsers run faster than JavaScript, the usual language of web pages.

## [0.18.0] - 2026-11-12

### Changed

- A new code editor.
- On a Mac, Cmd with an arrow key moves the cursor to the start or end of the line, or of the code.

### Fixed

- Line numbers in the code editor line up with their lines.

## [0.17.1] - 2026-11-12

### Changed

- Updated Flutter, the toolkit the app is built with, to version 3.50.0.

## [0.17.0] - 2026-11-04

### Added

- The console and the program page share a folder of files. A program can read a file you made, and the files it
  writes are still there for the next run.

## [0.16.2] - 2026-11-04

### Added

- More illustrations for lessons.

## [0.16.1] - 2026-11-03

### Changed

- Updated the licence texts of the parts that connect the app to the micro:bit.

## [0.16.0] - 2026-11-03

### Added

- Export your progress to a file, and import it in another browser.

### Changed

- The micro:bit editor indents by four spaces, like the other Python editors.
- Updated Flutter, the toolkit the app is built with, to version 3.47.9, and the code libraries it uses.

## [0.15.1] - 2026-10-31

### Added

- Lessons can contain tables.

## [0.15.0] - 2026-10-29

### Added

- The program page: write a program and run it in the browser. When it asks for input with `input()`, you type the
  answer in a terminal.
- New illustrations for future lessons.

### Changed

- Projects have their own web address, with `project` in it.

## [0.14.3] - 2026-10-29

### Changed

- The Tkinter page, for programs with windows, is available to everyone.

## [0.14.2] - 2026-10-28

### Added

- New scrollbars, which no longer cover the text beside them.

### Changed

- The console answers to the same keys as Python in a terminal, such as Ctrl+A to jump to the start of the line.
- Dialogs with a lot of text scroll inside a card.

### Fixed

- Button outlines are no longer cut off.
- The hint on how to leave the code editor no longer covers the first line of code.

## [0.14.1] - 2026-10-23

### Added

- Some short exercises give you room for more than one extra line.

### Changed

- Confetti comes out of the Run button that earned it.

## [0.14.0] - 2026-10-23

### Changed

- Lessons have illustrations instead of emoji, and the lesson tiles are taller.
- A new loading screen.

## [0.13.1] - 2026-10-22

### Changed

- All dialogs look the same.

## [0.13.0] - 2026-10-22

### Added

- Steps where you write tests with pytest, a tool for testing Python code.
- A lesson can recommend other lessons to do first.
- Start a lesson over from the lesson overview.

## [0.12.2] - 2026-10-19

### Changed

- Updated the code libraries the app is built on.

## [0.12.1] - 2026-10-18

### Changed

- The Tkinter page always runs the same version of its Linux computer, so it behaves the same for everyone.

## [0.12.0] - 2026-10-18

### Added

- Projects with windows, built with Tkinter.

## [0.11.0] - 2026-10-17

### Added

- The Tkinter page: run a program with windows on a small Linux computer inside your browser.

## [0.10.0] - 2026-10-17

### Added

- An About screen, with the app's version and the versions of everything it runs on.
- When the app runs into an error, it sends a report so the error can be fixed.

### Changed

- Python in the browser is updated to 3.15.0.

## [0.9.0] - 2026-10-15

### Added

- Exercises can read and write files.

## [0.8.1] - 2026-10-13

### Added

- A link can open the lesson overview at one lesson, or at a group of lessons such as a week.

## [0.8.0] - 2026-10-13

### Changed

- Lessons are stored in a new format, which makes the course easier to write and check.

## [0.7.1] - 2026-10-12

### Added

- A button on the micro:bit pages that opens the MicroPython documentation.

### Changed

- The button that sends a program to the micro:bit has a shorter label.

## [0.7.0] - 2026-10-11

### Changed

- The app starts faster. It downloads fewer files, all from its own website, and the loading screen shows how much
  has arrived.

## [0.6.1] - 2026-10-11

### Added

- Code examples have a copy button, and you can select their text.

## [0.6.0] - 2026-10-11

### Added

- Lists in lessons can use emoji as bullets.

## [0.5.1] - 2026-10-11

### Added

- A screen with the licences of the app and of everything it includes.

## [0.5.0] - 2026-10-09

### Changed

- Python editors indent by four spaces.

## [0.4.8] - 2026-10-09

### Added

- A warning on phones and tablets, where the code editor does not work well.

### Fixed

- Cards and tiles sink in when you press them, instead of shrinking.

## [0.4.7] - 2026-10-07

### Fixed

- The code editor shows `!=` and `>=` as the two characters you type, not as one symbol.

## [0.4.6] - 2026-10-06

### Changed

- The row at the top that shows where you are shortens long names instead of cutting them off.
- Some buttons show where they lead when you hover over them.

## [0.4.5] - 2026-10-06

### Fixed

- Confetti shows up again where it was missing.

## [0.4.4] - 2026-10-04

### Changed

- A result scrolls into view when it arrives.

## [0.4.3] - 2026-10-04

### Changed

- Week headings stay at the top while you scroll past their lessons.
- The bar at the top gets an edge once content scrolls under it.

## [0.4.2] - 2026-10-02

### Changed

- Python in the browser is updated to 3.14.8.
- More room in the large tiles of a menu.

## [0.4.1] - 2026-09-30

### Fixed

- Links in lessons open again.

## [0.4.0] - 2026-09-29

### Added

- Projects for the micro:bit: one program, built up over a series of tasks.

## [0.3.2] - 2026-09-29

### Added

- The code you type is kept, so it is still there after a reload or on a later visit.

## [0.3.1] - 2026-09-28

### Changed

- A new logo.

## [0.3.0] - 2026-09-24

### Added

- An introduction to a screen the first time you open it.
- Confetti when an exercise is right, and a button for more at the end of a lesson.
- A button that puts the starter code back.
- Lessons are grouped under headings, such as weeks.

### Changed

- A more playful look, with a new font for the text.
- Python only starts when a step needs it, so the app opens faster.
- An error message points at the line in your own code.

## [0.2.0] - 2026-09-18

### Added

- Dark mode, and the app follows the device's language.
- Steps that can be skipped.
- Zen mode: read a lesson without the bar at the top.
- An end page for every lesson.
- Match pairs, predict the output and put the lines in order: three new kinds of step.
- Stop a program that does not end.
- The console: Python, one line at a time.
- Program a BBC micro:bit over USB.
- Exercises that read input and work with files.

## [0.1.0] - 2026-08-31

### Added

- The first version: a Python course that runs your code in the browser.
