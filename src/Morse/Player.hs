{-# LANGUAGE CPP #-}
-- | Plays Morse code as a 700 Hz tone at about 20 words a minute. It writes
-- the tones to a temporary WAV file and plays it: with afplay on macOS, with
-- the Windows PlaySound call on Windows, and with the first of paplay,
-- pw-play, aplay, play or ffplay found on Linux and other systems.
-- A port of org.tauasa.apps.morse.MorsePlayer.
module Morse.Player
    ( wavData
    , playerCommand
    , play
    ) where

import Control.Exception (bracket)
import qualified Data.ByteString.Builder as B
import qualified Data.ByteString.Lazy as BL
import Data.Int (Int16)
import Data.Word (Word16, Word32)
import System.Directory (getTemporaryDirectory, removeFile)
import System.IO (hClose, hPutStrLn, openBinaryTempFile, stderr)
import Morse.Converter (trim)

#if defined(mingw32_HOST_OS)
import Foreign.C.String (CWString, withCWString)
import Foreign.Ptr (Ptr, nullPtr)

foreign import ccall unsafe "PlaySoundW"
    c_PlaySound :: CWString -> Ptr () -> Word32 -> IO Int
#else
import Control.Exception (IOException, try)
import System.Directory (findExecutable)
import System.Exit (ExitCode (..))
import System.Info (os)
import System.Process (proc, waitForProcess, withCreateProcess)
#endif

sampleRate, dotMs, dashMs, symbolGapMs, letterGapMs, wordGapMs, rampMs :: Int
sampleRate = 44100
dotMs = 60
dashMs = dotMs * 3
symbolGapMs = dotMs
letterGapMs = dotMs * 3
wordGapMs = dotMs * 7
rampMs = 10

samples :: Int -> Int
samples ms = truncate (fromIntegral (sampleRate * ms) / 1000 :: Double)

tone :: Int -> B.Builder
tone ms = foldMap sample [0 .. total - 1]
  where
    total = samples ms
    ramp = samples rampMs
    sample i = B.int16LE (truncate (value i * 32767))
    value i = 0.5 * envelope i * sin (2 * pi * 700 * fromIntegral i / fromIntegral sampleRate) :: Double
    envelope i
        | i < ramp = fromIntegral i / fromIntegral ramp
        | i > total - ramp = fromIntegral (total - i) / fromIntegral ramp
        | otherwise = 1

silence :: Int -> B.Builder
silence ms = mconcat (replicate (samples ms) (B.int16LE (0 :: Int16)))

-- The samples for a Morse string, with gaps between symbols, letters and words.
pcm :: String -> B.Builder
pcm morse = between (silence wordGapMs) (map word (splitWords morse))
  where
    word w = between (silence letterGapMs) (map letter (words (trim w)))
    letter code = between (silence symbolGapMs) (map symbol code)
    symbol '.' = tone dotMs
    symbol '-' = tone dashMs
    symbol _ = mempty
    between gap parts = mconcat (zipWith (<>) (mempty : repeat gap) parts)

splitWords :: String -> [String]
splitWords = go ""
  where
    go acc [] = [reverse acc]
    go acc (' ' : '/' : ' ' : rest) = reverse acc : go "" rest
    go acc (c : rest) = go (c : acc) rest

-- | A whole WAV file, header and 16-bit mono samples at 44.1 kHz, for a Morse string.
wavData :: String -> BL.ByteString
wavData morse = B.toLazyByteString (header <> B.lazyByteString samplesData)
  where
    samplesData = B.toLazyByteString (pcm morse)
    size = fromIntegral (BL.length samplesData) :: Word32
    header = B.string7 "RIFF" <> B.word32LE (36 + size) <> B.string7 "WAVEfmt "
        <> B.word32LE 16 <> B.word16LE 1 <> B.word16LE 1
        <> B.word32LE (fromIntegral sampleRate) <> B.word32LE (fromIntegral sampleRate * 2)
        <> B.word16LE (2 :: Word16) <> B.word16LE 16
        <> B.string7 "data" <> B.word32LE size

-- | The program and arguments that play a WAV file on macOS ("darwin") or
-- another system that isn't Windows, or Nothing when there's none. The
-- function says whether a program is on the PATH.
playerCommand :: Monad m => FilePath -> String -> (String -> m Bool) -> m (Maybe (String, [String]))
playerCommand path platform exists
    | platform == "darwin" = pure (Just ("afplay", [path]))
    | otherwise = firstOf
        [ ("paplay", [path]), ("pw-play", [path]), ("aplay", ["-q", path]), ("play", ["-q", path])
        , ("ffplay", ["-nodisp", "-autoexit", "-loglevel", "quiet", path]) ]
  where
    firstOf [] = pure Nothing
    firstOf (command@(program, _) : rest) = do
        found <- exists program
        if found then pure (Just command) else firstOf rest

-- | Plays a Morse string and waits until it ends. Returns False, with a
-- warning on standard error, when there's no way to play it.
play :: String -> IO Bool
play morse = do
    dir <- getTemporaryDirectory
    bracket (openBinaryTempFile dir "morse.wav") (\(path, _) -> removeFile path) $ \(path, handle) -> do
        BL.hPut handle (wavData morse)
        hClose handle
        playFile path

playFile :: FilePath -> IO Bool
#if defined(mingw32_HOST_OS)
playFile path = do
    -- SND_FILENAME | SND_NODEFAULT, and synchronous.
    played <- withCWString path $ \name -> c_PlaySound name nullPtr 0x00020002
    if played /= 0 then pure True else warn "Warning: Audio unavailable (PlaySound failed). --play will be skipped."
#else
playFile path = do
    command <- playerCommand path os (fmap (maybe False (const True)) . findExecutable)
    case command of
        Nothing -> warn "Warning: No audio player found (tried paplay, pw-play, aplay, play and ffplay). --play will be skipped."
        Just (program, args) -> do
            result <- try (withCreateProcess (proc program args) (\_ _ _ p -> waitForProcess p))
            case result :: Either IOException ExitCode of
                Right ExitSuccess -> pure True
                _ -> warn ("Warning: Audio unavailable (" ++ program ++ " didn't play the tones). --play will be skipped.")
#endif

warn :: String -> IO Bool
warn message = hPutStrLn stderr message >> pure False
