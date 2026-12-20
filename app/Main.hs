{-# LANGUAGE CPP #-}
-- | morse: converts text to Morse code and back, and can play it as tones.
-- A command-line port of https://github.com/Samoan-Radio-Shack/morse.
module Main (main) where

import Control.Monad (void)
import System.Environment (getArgs)
import System.Exit (ExitCode (..), exitWith)
import System.IO (hFlush, hPutStr, hSetEncoding, stderr, stdout, utf8)
import Morse.Cli (Outcome (..), run)
import Morse.Player (play)

#if defined(mingw32_HOST_OS)
import Data.Word (Word32)

foreign import ccall unsafe "SetConsoleOutputCP"
    c_SetConsoleOutputCP :: Word32 -> IO Int
#endif

main :: IO ()
main = do
#if defined(mingw32_HOST_OS)
    void (c_SetConsoleOutputCP 65001)
#endif
    hSetEncoding stdout utf8
    hSetEncoding stderr utf8
    outcome <- run <$> getArgs
    hPutStr stderr (err outcome)
    putStr (out outcome)
    hFlush stdout
    case playing outcome of
        Just morse -> void (play morse) >> putStr "♪ Done.\n"
        Nothing -> pure ()
    hFlush stdout
    exitWith (if exitCode outcome == 0 then ExitSuccess else ExitFailure (exitCode outcome))
