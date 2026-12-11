-- | Options related to Leios
module Cardano.Configuration.File.Leios
  ( LeiosConfiguration (..)
  , LeiosAdaptiveEndorsements (..)
  ) where

import Autodocodec
import Cardano.Configuration.Basic
  ( boundedDoubleCodec
  , optionalFieldStrict
  , optionalFieldWithStrict
  )
import Cardano.Ledger.BaseTypes (StrictMaybe (..))
import Data.Aeson (FromJSON, ToJSON)
import GHC.Generics (Generic)

-- | The Leios configuration. Each option is optional by nature: left out, the
-- node runs with the consensus default, which is not this package's to state.
-- So the section has no defaults in @defaults\/@, and no @f@ parameter: the
-- configuration file's form is already the resolved form.
data LeiosConfiguration = LeiosConfiguration
  { leiosAdaptiveEndorsements :: StrictMaybe LeiosAdaptiveEndorsements
  -- ^ Whether, and how, the node scales the endorser blocks it forges down
  -- when announcements miss their quorum. Left out, it does not: it forges
  -- endorser blocks at the capacity the protocol allows.
  }
  deriving (Generic, Show)
  deriving (FromJSON, ToJSON) via (Autodocodec LeiosConfiguration)

instance HasCodec LeiosConfiguration where
  codec =
    object "LeiosConfiguration" $
      LeiosConfiguration
        <$> optionalFieldStrict
          "LeiosAdaptiveEndorsements"
          ( "Scale the endorser blocks the node forges down when announcements miss"
              <> " their quorum, and back up while they make it. Left out, the node forges"
              <> " endorser blocks at the capacity the protocol allows"
          )
          .= leiosAdaptiveEndorsements

-- | How the endorser-block capacity follows missed quorums. Stating the object
-- turns the scaling on unless it says @Enabled: false@, as cardano-node reads
-- it. A factor left out takes the consensus default.
data LeiosAdaptiveEndorsements = LeiosAdaptiveEndorsements
  { adaptiveEndorsementsEnabled :: Bool
  , adaptiveEndorsementsDecrease :: StrictMaybe Double
  -- ^ The factor a missed quorum scales the capacity by, strictly between 0
  -- and 1.
  , adaptiveEndorsementsIncrease :: StrictMaybe Double
  -- ^ The share of the protocol's capacity a quorum made adds back, from 0 to
  -- 1.
  , adaptiveEndorsementsMinScale :: StrictMaybe Double
  -- ^ The share of the protocol's capacity the scaling never goes below, from
  -- 0 to 1.
  }
  deriving (Generic, Show)
  deriving (FromJSON, ToJSON) via (Autodocodec LeiosAdaptiveEndorsements)

instance HasCodec LeiosAdaptiveEndorsements where
  codec =
    object "LeiosAdaptiveEndorsements" $
      LeiosAdaptiveEndorsements
        <$> optionalFieldWithDefault
          "Enabled"
          True
          "Whether to scale the endorser blocks down. Stating the object turns it on unless this is false"
          .= adaptiveEndorsementsEnabled
        <*> optionalFieldWithStrict
          "Decrease"
          decreaseCodec
          ( "The factor a missed quorum scales the capacity by, strictly between 0 and 1."
              <> " Left out, the consensus default applies (0.8)"
          )
          .= adaptiveEndorsementsDecrease
        <*> optionalFieldWithStrict
          "Increase"
          share
          ( "The share of the protocol's capacity a quorum made adds back, from 0 to 1."
              <> " Left out, the consensus default applies (0.02)"
          )
          .= adaptiveEndorsementsIncrease
        <*> optionalFieldWithStrict
          "MinScale"
          share
          ( "The share of the protocol's capacity the scaling never goes below, from 0 to 1."
              <> " Left out, the consensus default applies (0.1)"
          )
          .= adaptiveEndorsementsMinScale
   where
    share = boundedDoubleCodec (Just 0) (Just 1)
    -- Consensus takes the factor in the open interval (0, 1). The schema can
    -- state only inclusive bounds, so the parser rejects the two ends.
    decreaseCodec = bimapCodec strictlyInside id share
    strictlyInside d
      | d > 0 && d < 1 = Right d
      | otherwise = Left ("Decrease must be strictly between 0 and 1, not " <> show d)
