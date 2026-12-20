# morse-haskell

Converts text to Morse code and back from the command line, and can play it as tones. It's a Haskell port of [morse](https://github.com/Samoan-Radio-Shack/morse), without the GUI, and runs on macOS, Windows and Linux.

```
$ morse encode "Hello World"
┌─ Input (Text) ────────────────────────────────────────
│  Hello World
├─ Output (Morse) ──────────────────────────────────────
│  .... . .-.. .-.. --- / .-- --- .-. .-.. -..
└────────────────────────────────────────────────────────
```

## Build and run it

Install GHC and cabal with [GHCup](https://www.haskell.org/ghcup/) (or `brew install ghc cabal-install` on macOS). It needs no packages beyond the ones GHC comes with. Then, from this folder:

```bash
cabal run morse -- encode "Hello World"
cabal run morse -- decode ".... . .-.. .-.. --- / .-- --- .-. .-.. -.."
cabal run morse -- encode --play "SOS"
cabal run morse -- --help
```

`cabal install` puts `morse` on your `PATH`.

## Morse format

`.` is a dot and `-` a dash, one space separates letters, and ` / ` separates words. It knows A to Z in either case, 0 to 9, and `. , ? ! - / @ ( )`. [SPEC.md](SPEC.md) has every rule, and every error message.

## Sound

`--play` plays a 700 Hz tone at about 20 words a minute: through `afplay` on macOS, through Windows' own `PlaySound`, and on Linux through the first of `paplay`, `pw-play`, `aplay`, `play` and `ffplay` it finds. With none of those, it prints a warning and skips the sound.

## Tests

```bash
cabal test
```

They cover the conversion, the WAV it plays and the command line, and CI runs them on macOS, Ubuntu and Windows. None plays sound.

## License

MIT, as [morse](https://github.com/Samoan-Radio-Shack/morse) is. See [LICENSE](LICENSE).
