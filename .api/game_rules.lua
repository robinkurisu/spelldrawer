---@meta
-- Generated file. Do not edit.

---The game rules object. Supplies field completion for the handle returned by `game_rules.get`; the value is the same userdata a plain `raw_ptr` would be, so any field the runtime cannot read stays absent.
---@class C_CitadelGameRules : raw_ptr
---@field __m_pChainEntity raw_ptr
---@field m_nTotalPausedTicks integer
---@field m_nPauseStartTick integer
---@field m_bGamePaused boolean
---@field m_bFreezePeriod boolean
---@field m_fLevelStartTime number
---@field m_flGameStartTime number
---@field m_flGameStateStartTime number
---@field m_flGameStateEndTime number
---@field m_flRoundStartTime number
---@field m_flPlayOfTheGameStateEndTime number
---@field m_eGameState integer
---@field m_hTowerAmber integer
---@field m_hTowerSapphire integer
---@field m_bEnemyInAmberBase boolean
---@field m_bEnemyInSapphireBase boolean
---@field m_bEnemyPlayersInAmberBase boolean
---@field m_bEnemyPlayersInSapphireBase boolean
---@field m_bMatchSafeToAbandon boolean
---@field m_bMatchNotScored boolean
---@field m_tAbandonTriggerEarlyTime number
---@field m_bAbandonTriggerSapphire boolean
---@field m_bAbandonTriggerAmber boolean
---@field m_eMatchMode integer
---@field m_eGameMode integer
---@field m_unSpectatorCount integer
---@field m_unExpectedPlayerCount integer
---@field m_nHideoutOwner integer
---@field m_hTrooperMinimap integer
---@field m_iWinningTeam integer
---@field m_nCorruptedPenaltySeed integer
---@field m_nNumCorruptedItemsLimit integer
---@field m_nKothScoringTeam integer
---@field m_timeKothScoring number
---@field m_timeKothCashInStarted number
---@field m_timeKothGiveUp number
---@field m_nAmberGold integer
---@field m_nSapphireGold integer
---@field m_hCurrentHeroDrafterRebels integer
---@field m_hCurrentHeroDrafterCombine integer
---@field m_bDontUploadStats boolean
---@field m_iMidbossKillCount integer
---@field m_iAmberRejuvCount integer
---@field m_iSapphireRejuvCount integer
---@field m_tNextMidBossSpawnTime number
---@field m_bServerPaused boolean
---@field m_iPauseTeam integer
---@field m_nMatchClockUpdateTick integer
---@field m_flMatchClockAtLastUpdate number
---@field m_flPauseTime number
---@field m_fPauseRawTime number
---@field m_fPauseCurTime number
---@field m_fUnpauseRawTime number
---@field m_fUnpauseCurTime number
---@field m_nLastPreGameCount integer
---@field m_eGGTeam integer
---@field m_flGGEndsAtTime number
---@field m_bGGMarkAsNotScored boolean
---@field m_unMatchID raw_ptr
---@field m_sGameplayExperiment string
---@field m_ExperimentTokenHashCode integer
---@field m_nPlayerDeathEventID integer
---@field m_nReplayChangedEvent integer
---@field m_nGameOverEvent integer
---@field m_flHeroDiedTime number
---@field m_pPlayOfTheGame raw_ptr
---@field m_tStreetBrawl raw_ptr

game_rules = {}

---Returns a handle to the game rules object.
---@return C_CitadelGameRules? # Handle to the game rules object, nil when it is not available yet.
function game_rules.get() end

---Returns the elapsed match time.
---The result excludes any time the game has spent paused.
---@return number # Elapsed match time in seconds, 0 when unavailable.
function game_rules.game_time() end

---Returns the current match id.
---@return integer # Match id, 0 when not currently connected to a match.
function game_rules.match_id() end
