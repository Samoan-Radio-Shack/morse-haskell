# SPEC: morse-haskell

morse-haskell is a command-line port of [morse](https://github.com/Samoan-Radio-Shack/morse), a Java app that converts text to Morse code and back and can play it as tones. This port has the Java version's command line and leaves out its GUI. It runs on macOS, Windows and Linux.

Status: draft, written 2026-12-20, from morse at `25d036e`.

## What it does

| Requirement | |
|---|---|
| R1 | `morse encode <text>` prints the text and its Morse code. |
| R2 | `morse decode <morse>` prints the Morse code and its text. |
| R3 | `--play`, anywhere after the command, also plays the Morse code as tones once the output is printed, and waits for them to end. |
| R4 | `--help` or `-h` as the command, or `--help` anywhere after it, prints the help and exits 0. |
| R5 | Every word after the command that isn't an option is joined with one space, then trimmed, to make the input. |
| R6 | The command is matched without regard to case: `ENCODE` works. Options are matched exactly. |
| R7 | Runs the same way on macOS, Windows and Linux, from the same source. |

## The table

45 characters, each with one code, and no two sharing a code:

- Letters A to Z, in either case. Lower case encodes as upper case, and decoding gives upper case.
- Digits 0 to 9.
- Punctuation `. , ? ! - / @ ( )`.

The codes are the Java version's (`MorseConverter.java`), which are the international ones.

## Encoding

1. Empty or blank text is refused: `Input text must not be empty.`
2. The text is trimmed and upper-cased, then split into words at each run of whitespace.
3. Each character becomes its code, with one space between codes, and words are joined with ` / `.
4. A character with no code is refused, naming it in upper case, its position in the word counting from 1, and the upper-cased word: `Unsupported character: '#' (position 1 in word "#WORLD").`

## Decoding

1. Empty or blank Morse is refused: `Input Morse code must not be empty.`
2. The Morse is trimmed, and any run of two or more spaces becomes one.
3. It's split into words at ` / `, each word into codes at single spaces, and an empty code is skipped.
4. Each code becomes its character, and words are joined with one space.
5. A code with no character is refused: `Unknown Morse sequence: '..---.'.`

## Output

Output and its frame are UTF-8, on every platform, the Windows console included. Encoding `Hello World` prints:

```
┌─ Input (Text) ────────────────────────────────────────
│  Hello World
├─ Output (Morse) ──────────────────────────────────────
│  .... . .-.. .-.. --- / .-- --- .-. .-.. -..
└────────────────────────────────────────────────────────
```

Each heading line is filled with `─` to 56 characters, and the last line is `└` and 56 `─`, as the Java version prints them. With `--play`, it then prints an empty line, `♪ Playing Morse tones...`, plays the tones, and prints `♪ Done.`

## Errors

Each goes to standard error as `ERROR: <message>`, and the program exits 1.

| When | Message |
|---|---|
| No arguments | `No command specified.`, and `Run with --help for usage information.` on standard output |
| `gui` | `morse-haskell has no GUI. Use 'encode' or 'decode'.` |
| Any other command | `Unknown command: '<as typed>'. Expected 'encode' or 'decode'.` |
| No input after the options | `No input provided.` |
| Encoding or decoding refuses the input | That message, from the two sections above |

**One change from the Java version:** it prints the input half of the frame before it finds an error, so a refused input leaves a half-drawn box on standard output. This port checks the input first and prints nothing on standard output when it fails.

## Tones

A 700 Hz sine wave at half of full scale, 16-bit mono at 44.1 kHz, about 20 words a minute:

| | ms |
|---|---|
| Dot | 60 |
| Dash | 180 |
| Gap between the dots and dashes of a letter | 60 |
| Gap between letters | 180 |
| Gap between words | 420 |

Each tone fades in over its first 10 ms and out over its last 10 ms, so it doesn't click. Playing what was decoded plays the input as typed.

When there's no way to play sound, it prints a warning starting `Warning:` on standard error, skips the tones, and still exits 0, as the Java version does.

## How this port does it

- **Haskell, built with GHC and cabal**, using only the libraries that come with GHC, so it needs nothing from Hackage. Tested with GHC 9.14.
- `Morse.Converter` encodes and decodes, `Morse.Player` makes and plays the tones, and `Morse.Cli` works out what a run prints and plays. `app/Main.hs` prints it and plays it.
- `Morse.Cli.run` is a pure function from the arguments to what to print, the exit code and what to play, so the tests check the command line without running it.
- **Sound:** the tones go into a temporary WAV file, deleted afterwards. macOS plays it with `afplay` and Windows with the `PlaySound` call from `winmm`. On Linux and other systems, it's the first of `paplay`, `pw-play`, `aplay`, `play` and `ffplay` found on the `PATH`, and with none of them there's no sound. Players are started directly, never through a shell.
- **Characters:** encoding reads the input a code point at a time.
- **Windows console:** it switches the console to UTF-8 so the frame shows.
- **Build and test:** `cabal build` builds it, `cabal test` runs the tests, and `cabal install` puts `morse` on the `PATH`. The tests cover the converter's cases, the Java version's own included, the WAV's format and timing, which player each system gets, and the command line's output, errors and exit codes. CI runs them on macOS, Ubuntu and Windows. No test plays sound.

## Not in this port

- The GUI, and the `gui` command.
- A prebuilt download. Building it is in the README.
