-- | The tests: the Java version's MorseConverterTest cases and more, the
-- WAV's format and timing, which player each system gets, and the command
-- line's output, errors and exit codes. None plays sound.
module Main (main) where

import Control.Monad (unless)
import Data.Bits (shiftL, (.|.))
import qualified Data.ByteString.Lazy as BL
import Data.Functor.Identity (runIdentity)
import Data.IORef (modifyIORef, newIORef, readIORef)
import Data.Int (Int16)
import Data.List (isInfixOf, nub)
import qualified Data.Map.Strict as Map
import System.Exit (exitFailure)
import Morse.Cli (Outcome (..), run)
import Morse.Converter (decode, encode, encodeMap)
import Morse.Player (playerCommand, wavData)

main :: IO ()
main = do
    failures <- newIORef (0 :: Int)
    count <- newIORef (0 :: Int)
    let check name ok = do
            modifyIORef count (+ 1)
            unless ok (modifyIORef failures (+ 1) >> putStrLn ("not ok - " ++ name))
        same name got expected = do
            check name (got == expected)
            unless (got == expected) (putStrLn ("#   got:      " ++ show got ++ "\n#   expected: " ++ show expected))
    converterTests same
    playerTests check same same
    commandTests check same
    total <- readIORef count
    failed <- readIORef failures
    putStrLn (show total ++ " tests, " ++ show failed ++ " failed")
    unless (failed == 0) exitFailure


converterTests :: (String -> Either String String -> Either String String -> IO ()) -> IO ()
converterTests same = do
    same "a single letter" (encode "A") (Right ".-")
    same "a word" (encode "SOS") (Right "... --- ...")
    same "words are split by \" / \"" (encode "HI THERE") (Right ".... .. / - .... . .-. .")
    same "lower case is the same as upper" (encode "a") (Right ".-")
    same "digits" (encode "123") (Right ".---- ..--- ...--")
    same "punctuation" (encode ".") (Right ".-.-.-")
    same "an unsupported character is refused, naming where it is" (encode "Hello #World")
        (Left "Unsupported character: '#' (position 1 in word \"#WORLD\").")
    same "blank text is refused" (encode "   ") (Left "Input text must not be empty.")
    same "a single code" (decode ".-") (Right "A")
    same "a word in Morse" (decode "... --- ...") (Right "SOS")
    same "words in Morse" (decode ".... .. / - .... . .-. .") (Right "HI THERE")
    same "digits in Morse" (decode ".---- ..--- ...--") (Right "123")
    same "an unknown code is refused" (decode "..---.") (Left "Unknown Morse sequence: '..---.'.")
    same "empty Morse is refused" (decode "") (Left "Input Morse code must not be empty.")
    same "a round trip" (encode "HELLO WORLD" >>= decode) (Right "HELLO WORLD")
    same "a round trip with digits" (encode "MEETING AT 3PM" >>= decode) (Right "MEETING AT 3PM")
    same "any whitespace between words is one break" (encode "  two\t\n words  ") (Right "- .-- --- / .-- --- .-. -.. ...")
    same "extra spaces in Morse are ignored" (decode "  ...   ---   ...  /  ..  ") (Right "SOS I")
    same "a letter outside the table is named" (encode "\241")
        (Left "Unsupported character: '\209' (position 1 in word \"\209\").")
    same "all 45 characters have a code" (Right (show (Map.size encodeMap))) (Right "45")
    same "no two characters share a code" (Right (show (length (nub (Map.elems encodeMap))))) (Right "45")
    mapM_ (\(ch, code) -> same (ch : " round-trips") (decode code) (Right [ch])) (Map.toList encodeMap)

-- 44.1 kHz, 16-bit mono: 2 bytes a sample.
bytes :: Int -> Int
bytes ms = truncate (fromIntegral (44100 * ms) / 1000 :: Double) * 2

little :: BL.ByteString -> Int -> Int -> Int
little wav offset size = foldr (\i acc -> acc .|. (fromIntegral (BL.index wav (fromIntegral (offset + i))) `shiftL` (8 * i))) 0 [0 .. size - 1]

playerTests :: (String -> Bool -> IO ()) -> (String -> Int -> Int -> IO ()) -> (String -> [Int] -> [Int] -> IO ()) -> IO ()
playerTests check same sameList = do
    let dataLength wav = do
            check "a RIFF WAVE file" (BL.take 4 wav == BL.pack [82, 73, 70, 70] && BL.take 8 (BL.drop 8 wav) == BL.pack [87, 65, 86, 69, 102, 109, 116, 32])
            check "16-bit mono PCM at 44.1 kHz"
                (map (uncurry (little wav)) [(16, 4), (20, 2), (22, 2), (24, 4), (28, 4), (32, 2), (34, 2)] == [16, 1, 1, 44100, 88200, 2, 16])
            check "then the samples" (BL.take 4 (BL.drop 36 wav) == BL.pack [100, 97, 116, 97])
            let size = little wav 40 4
            same "the data chunk says how long it is" (fromIntegral (BL.length wav)) (44 + size)
            same "and so does the RIFF header" (little wav 4 4) (36 + size)
            pure size
    dataLength (wavData ".") >>= \n -> same "a dot is 60 ms" n (bytes 60)
    dataLength (wavData "-") >>= \n -> same "a dash is 180 ms" n (bytes 180)
    dataLength (wavData "..") >>= \n -> same "symbols in a letter are 60 ms apart" n (3 * bytes 60)
    dataLength (wavData ". .") >>= \n -> same "letters are 180 ms apart" n (2 * bytes 60 + bytes 180)
    dataLength (wavData ". / .") >>= \n -> same "words are 420 ms apart" n (2 * bytes 60 + bytes 420)

    let dot = BL.drop 44 (wavData ".")
        sample i = fromIntegral (fromIntegral (little dot (2 * i) 2) :: Int16) :: Int
        samplesOfDot = map sample [0 .. fromIntegral (BL.length dot) `div` 2 - 1]
        peak = maximum (map abs samplesOfDot)
    sameList "a tone starts silent, so it does not click" (take 1 samplesOfDot) [0]
    check "and peaks at about half of full scale" (peak > 16000 && peak <= 16384)
    check "a gap is silent" (BL.all (== 0) (BL.take (fromIntegral (bytes 180)) (BL.drop (fromIntegral (44 + bytes 60)) (wavData ". ."))))

    let command platform found = runIdentity (playerCommand "x.wav" platform (pure . (`elem` found)))
    check "macOS plays with afplay" (command "darwin" [] == Just ("afplay", ["x.wav"]))
    check "Linux plays with the first player it finds" (command "linux" ["aplay", "ffplay"] == Just ("aplay", ["-q", "x.wav"]))
    check "and with none, there is no command" (command "linux" [] == Nothing)

commandTests :: (String -> Bool -> IO ()) -> (String -> Outcome -> Outcome -> IO ()) -> IO ()
commandTests check same = do
    same "encode prints the Java version's frame, the words joined" (run ["encode", "Hello", "World"]) $
        Outcome 0 (unlines
            [ "┌─ Input (Text) ────────────────────────────────────────"
            , "│  Hello World"
            , "├─ Output (Morse) ──────────────────────────────────────"
            , "│  .... . .-.. .-.. --- / .-- --- .-. .-.. -.."
            , "└────────────────────────────────────────────────────────" ]) "" Nothing
    same "decode is not case-sensitive, and --play plays the input as typed" (run ["DECODE", "-- --- .-. ... .", "--play"]) $
        Outcome 0 (unlines
            [ "┌─ Input (Morse) ───────────────────────────────────────"
            , "│  -- --- .-. ... ."
            , "├─ Output (Text) ───────────────────────────────────────"
            , "│  MORSE"
            , "└────────────────────────────────────────────────────────"
            , ""
            , "♪ Playing Morse tones..." ]) "" (Just "-- --- .-. ... .")
    check "encode plays the Morse" (playing (run ["encode", "--play", "sos"]) == Just "... --- ...")
    let failsWith name args message = same name (run args) (Outcome 1 "" ("ERROR: " ++ message ++ "\n") Nothing)
    failsWith "an unknown code fails, printing only the error" ["decode", "..---."] "Unknown Morse sequence: '..---.'."
    failsWith "a character with no code fails" ["encode", "ab#"] "Unsupported character: '#' (position 3 in word \"AB#\")."
    failsWith "an unknown command fails" ["translate", "x"] "Unknown command: 'translate'. Expected 'encode' or 'decode'."
    failsWith "gui fails" ["gui"] "morse-haskell has no GUI. Use 'encode' or 'decode'."
    failsWith "no input fails" ["encode", "--play"] "No input provided."
    same "no command fails, pointing at --help" (run [])
        (Outcome 1 "Run with --help for usage information.\n" "ERROR: No command specified.\n" Nothing)
    mapM_ (\args -> check ("help: " ++ unwords args)
                (exitCode (run args) == 0 && "USAGE:\n  morse <command> [options] <input>\n" `isInfixOf` out (run args)))
        [["--help"], ["-h"], ["encode", "--help", "x"]]
