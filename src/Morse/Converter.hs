-- | Converts text to Morse code and back. Letters are separated by one space,
-- words by " / ". A port of org.tauasa.apps.morse.MorseConverter.
module Morse.Converter
    ( encode
    , decode
    , encodeMap
    , trim
    ) where

import Data.Char (isSpace, toUpper)
import Data.List (intercalate)
import qualified Data.Map.Strict as Map

table :: [(Char, String)]
table =
    -- Letters
    [ ('A', ".-"),    ('B', "-..."),  ('C', "-.-."),  ('D', "-..")
    , ('E', "."),     ('F', "..-."),  ('G', "--."),   ('H', "....")
    , ('I', ".."),    ('J', ".---"),  ('K', "-.-"),   ('L', ".-..")
    , ('M', "--"),    ('N', "-."),    ('O', "---"),   ('P', ".--.")
    , ('Q', "--.-"),  ('R', ".-."),   ('S', "..."),   ('T', "-")
    , ('U', "..-"),   ('V', "...-"),  ('W', ".--"),   ('X', "-..-")
    , ('Y', "-.--"),  ('Z', "--..")
    -- Digits
    , ('0', "-----"), ('1', ".----"), ('2', "..---"), ('3', "...--")
    , ('4', "....-"), ('5', "....."), ('6', "-...."), ('7', "--...")
    , ('8', "---.."), ('9', "----.")
    -- Punctuation
    , ('.', ".-.-.-"), (',', "--..--"), ('?', "..--..")
    , ('!', "-.-.--"), ('-', "-....-"), ('/', "-..-.")
    , ('@', ".--.-."), ('(', "-.--."),  (')', "-.--.-")
    ]

-- | The table, character to code.
encodeMap :: Map.Map Char String
encodeMap = Map.fromList table

decodeMap :: Map.Map String Char
decodeMap = Map.fromList [(code, ch) | (ch, code) <- table]

-- | The string without whitespace at either end.
trim :: String -> String
trim = dropWhileEnd' . dropWhile isSpace
  where dropWhileEnd' = reverse . dropWhile isSpace . reverse

-- | Encodes plain text, or gives the message for blank text or a character
-- with no code. Case doesn't matter, and any run of whitespace is one break.
encode :: String -> Either String String
encode text
    | all isSpace text = Left "Input text must not be empty."
    | otherwise = intercalate " / " <$> mapM encodeWord (words (map toUpper (trim text)))
  where
    encodeWord word = unwords <$> mapM (encodeChar word) (zip [1 :: Int ..] word)
    encodeChar word (position, ch) = case Map.lookup ch encodeMap of
        Just code -> Right code
        Nothing -> Left ("Unsupported character: '" ++ [ch] ++ "' (position " ++ show position
                         ++ " in word \"" ++ word ++ "\").")

-- | Decodes Morse code: '.' and '-', one space between letters, " / "
-- between words. Gives the message for blank input or a sequence with no
-- character.
decode :: String -> Either String String
decode morse
    | all isSpace morse = Left "Input Morse code must not be empty."
    | otherwise = unwords <$> mapM decodeWord (splitOn " / " (squeeze (trim morse)))
  where
    decodeWord word = mapM decodeCode (filter (not . null) (splitOn " " (trim word)))
    decodeCode code = maybe (Left ("Unknown Morse sequence: '" ++ code ++ "'.")) Right (Map.lookup code decodeMap)

-- Any run of two or more spaces as one.
squeeze :: String -> String
squeeze (' ' : ' ' : rest) = squeeze (' ' : rest)
squeeze (c : rest) = c : squeeze rest
squeeze [] = []

-- The parts of a string between each occurrence of a separator.
splitOn :: String -> String -> [String]
splitOn separator = go ""
  where
    size = length separator
    go acc [] = [reverse acc]
    go acc s@(c : rest)
        | take size s == separator = reverse acc : go "" (drop size s)
        | otherwise = go (c : acc) rest
