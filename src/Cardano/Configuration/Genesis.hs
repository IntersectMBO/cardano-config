-- | Reading and decoding the era genesis files referenced by a node
-- configuration. The genesis JSON is decoded with the ledger's own @aeson@
-- 'FromJSON' instances, and the file hash is checked exactly as the node does: a
-- @Blake2b_256@ hash of the raw file bytes, compared against the optional
-- expected hash from the configuration.
module Cardano.Configuration.Genesis
  ( -- * Errors
    GenesisReadError (..)
  , genesisErrorFile
  , renderGenesisReadError

    -- * Reading genesis files
  , readGenesisFile
  , genesisFileHash
  ) where

import Cardano.Crypto.Hash (Blake2b_256, Hash, hashToStringAsHex, hashWith)
import Cardano.Ledger.BaseTypes (Mismatch (Mismatch), Relation (RelEQ))
import Control.Exception (IOException, displayException, try)
import Data.Aeson (FromJSON)
import qualified Data.Aeson as Aeson
import Data.ByteString (ByteString)
import qualified Data.ByteString as BS
import GHC.IO.Exception (IOException (ioe_filename, ioe_handle))

-- | A failure while reading, hash-checking or decoding a genesis file.
data GenesisReadError
  = -- | The file could not be read.
    GenesisFileReadError FilePath IOException
  | -- | The file's @Blake2b_256@ hash did not match the expected hash from the
    -- configuration. The 'Mismatch' supplies the file's hash and expects the
    -- configuration's.
    GenesisHashMismatch
      FilePath
      (Mismatch RelEQ (Hash Blake2b_256 ByteString))
  | -- | The file's contents could not be decoded into the era genesis.
    GenesisDecodeError FilePath String
  deriving Show

-- | The path of the genesis file the error concerns.
genesisErrorFile :: GenesisReadError -> Maybe FilePath
genesisErrorFile = \case
  GenesisFileReadError fp _ -> Just fp
  GenesisHashMismatch fp _ -> Just fp
  GenesisDecodeError fp _ -> Just fp

-- | The error in words. The message leaves the file out, since the caller gives
-- it ('genesisErrorFile'): a read error is the system's message without the
-- file, or the handle that would name it.
renderGenesisReadError :: GenesisReadError -> String
renderGenesisReadError = \case
  GenesisFileReadError _ e -> displayException e{ioe_filename = Nothing, ioe_handle = Nothing}
  GenesisHashMismatch _ (Mismatch actual expected) ->
    "the file's hash is "
      <> hashToStringAsHex actual
      <> ", but the configuration gives "
      <> hashToStringAsHex expected
  GenesisDecodeError _ e -> "could not decode the file: " <> e

-- | Read a genesis file, check its hash and decode it with the ledger's @aeson@
-- 'FromJSON' instance.
--
-- The hash is computed over the raw file bytes (matching the node), so the file
-- is read strictly and hashed before decoding.
readGenesisFile ::
  FromJSON a =>
  -- | The expected file hash, if the configuration pinned one.
  Hash Blake2b_256 ByteString ->
  -- | The file to read.
  FilePath ->
  IO (Either GenesisReadError a)
readGenesisFile expected fp = do
  result <- try (BS.readFile fp)
  pure $ case result of
    Left e -> Left (GenesisFileReadError fp e)
    Right bytes ->
      let actual = hashWith id bytes
       in if expected /= actual
            then Left (GenesisHashMismatch fp (Mismatch actual expected))
            else case Aeson.eitherDecodeStrict' bytes of
              Left err -> Left (GenesisDecodeError fp err)
              Right a -> Right a

-- | The hash a configuration pins an (aeson) era genesis file to: the
-- @Blake2b_256@ hash of its raw bytes, as 'readGenesisFile' checks it.
genesisFileHash :: FilePath -> IO (Either GenesisReadError (Hash Blake2b_256 ByteString))
genesisFileHash fp = do
  result <- try (BS.readFile fp)
  pure $ case result of
    Left e -> Left (GenesisFileReadError fp e)
    Right bytes -> Right (hashWith id bytes)
