-- | The command line: what to print, where, and what to play, for a list of
-- arguments. Main does the printing and the playing.
module Morse.Cli
    ( Outcome (..)
    , run
    ) where

import Data.Char (toLower)
import Morse.Converter (decode, encode, trim)

-- | What a run prints and plays. With 'playing', main prints 'out', plays the
-- Morse code, then prints "♪ Done.".
data Outcome = Outcome
    { exitCode :: Int
    , out :: String
    , err :: String
    , playing :: Maybe String
    } deriving (Eq, Show)

width :: Int
width = 56

help :: String
help = unlines
    [ "╔══════════════════════════════════════════════════╗"
    , "║           Morse Code Converter v1.0.0            ║"
    , "╚══════════════════════════════════════════════════╝"
    , ""
    , "USAGE:"
    , "  morse <command> [options] <input>"
    , ""
    , "COMMANDS:"
    , "  encode    Convert plain text to Morse code"
    , "  decode    Convert Morse code to plain text"
    , ""
    , "OPTIONS:"
    , "  --play    Play audio tones while printing output"
    , "  --help    Show this help message"
    , ""
    , "MORSE FORMAT:"
    , "  . = dot      - = dash"
    , "  (space)  = letter separator"
    , "  /        = word separator"
    , ""
    , "EXAMPLES:"
    , "  morse encode \"Hello World\""
    , "  morse encode --play \"SOS\""
    , "  morse decode \"... --- ...\""
    , "  morse decode --play \".... . .-.. .-.. --- / .-- --- .-. .-.. -..\""
    , ""
    , "SUPPORTED CHARACTERS:"
    , "  A-Z, 0-9, and punctuation: . , ? ! - / @ ( )"
    ]

failure :: String -> Outcome
failure message = Outcome 1 "" ("ERROR: " ++ message ++ "\n") Nothing

success :: String -> Outcome
success text = Outcome 0 text "" Nothing

-- A heading line, filled with rules to the Java version's width.
rule :: String -> String
rule heading = heading ++ replicate (width - length heading) '─' ++ "\n"

-- | What to do for these arguments, the program's name left out.
run :: [String] -> Outcome
run [] = (failure "No command specified.") { out = "Run with --help for usage information.\n" }
run (first : rest)
    | first == "--help" || first == "-h" = success help
    | command == "gui" = failure "morse-haskell has no GUI. Use 'encode' or 'decode'."
    | command /= "encode" && command /= "decode" =
        failure ("Unknown command: '" ++ first ++ "'. Expected 'encode' or 'decode'.")
    | "--help" `elem` rest = success help
    | null input = failure "No input provided."
    | otherwise = either failure frame result
  where
    command = map toLower first
    encoding = command == "encode"
    wantsPlay = "--play" `elem` rest
    input = trim (unwords (filter (/= "--play") rest))
    result = if encoding then encode input else decode input
    frame output =
        let text = rule ("┌─ Input (" ++ (if encoding then "Text" else "Morse") ++ ") ")
                ++ "│  " ++ input ++ "\n"
                ++ rule ("├─ Output (" ++ (if encoding then "Morse" else "Text") ++ ") ")
                ++ "│  " ++ output ++ "\n"
                ++ "└" ++ replicate width '─' ++ "\n"
         in if wantsPlay
                then Outcome 0 (text ++ "\n♪ Playing Morse tones...\n") ""
                        (Just (if encoding then output else input))
                else success text
