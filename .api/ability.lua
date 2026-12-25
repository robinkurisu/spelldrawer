---@meta
-- Generated file. Do not edit.

---An ability or item owned by an entity.
---Every entity method is available on an ability as well.
---@class ability : entity
ability = {}

---Returns the ability cast range.
---@return number # The cast range.
function ability:get_cast_range() end

---Returns weapon data for an ability's named context.
---@param context? string Weapon context; omitted for the primary weapon.
---@return raw_ptr? # Weapon data, nil if no matching context exists.
---@nodiscard
function ability:get_weapon_info(context) end

---Returns the current ability level.
---@return integer # The current level.
function ability:get_level() end

---Returns ability cooldown.
---@return number # The current cooldown.
function ability:get_cooldown() end

---Returns the ability aoe radius.
---@return number # The aoe radius.
function ability:get_aoe_radius() end

---Returns whether the ability can be executed right now.
---@return Enum.AbilityExecuteState # Execution state; compare against the named constants rather than against bare numbers.
function ability:can_be_executed() end

---Returns array of abilities that imbue(affect, upgrade. Like some items reduce cooldown etc) this ability.
---@return ability[]
function ability:get_imbued_abilities() end

---Returns whether the ability is imbued(affected, upgraded) by the ability.
---@param m_nSubclassID integer The ability to check against.
---@return boolean
function ability:has_imbue_for(m_nSubclassID) end

---Returns the ability property.
---@param name string The property name.
---@return raw_ptr?
function ability:get_property(name) end

---Returns the ability's current target.
---Resolves only for abilities owned by the local player's pawn; any other ability always returns nil.
---@return entity? # Target entity, nil when the ability has no target.
function ability:get_target() end

---Returns an ability property scaled for its current level.
---@param name string The property name.
---@return number? # Nil when the property does not exist.
function ability:get_scaled_property(name) end

---Returns the property bonuses granted by a specific ability upgrade tier.
---@param tier integer Upgrade tier to read, 1-indexed.
---@return table<string, string>|nil # Property name to bonus value. Nil when the tier does not exist or the ability is invalid.
function ability:get_upgrade(tier) end

---Returns the property bonuses granted by every ability upgrade tier.
---@return table<string, string>[]|nil # One table per tier, indexed from 1 in tier order. Nil when the ability has no upgrade tiers or is invalid.
function ability:get_upgrades() end

---Returns every entity inside a cone-shaped area, filtered by team and line of sight from owner.
---@param team_num Enum.TeamNum Team candidates must belong to.
---@param start_pos Vector|Vec2 Cone origin.
---@param direction Vector|Vec2 Cone facing direction.
---@param distance number Maximum distance from start_pos, in world units.
---@param half_width number Cone width at its origin, in world units.
---@param cone_angle number Cone half-angle, in degrees.
---@param owner entity Entity the visibility check is performed from.
---@param los_check ELOSCheck Line-of-sight check mode applied to each candidate.
---@param include_extra_2d_cone boolean Widens the cone check with an additional 2D pass.
---@return entity[]? # Matching entities, nil when the ability or owner is invalid.
function ability:find_entities_in_cone(team_num, start_pos, direction, distance, half_width, cone_angle, owner, los_check, include_extra_2d_cone) end

---Ability data returned by entity:get_vdata.
---@class CitadelAbilityVData : raw_ptr
---@field m_eAbilityType integer
---@field m_eItemSlotType integer
---@field m_bDisabled boolean
---@field m_bDisabledOnExperimental boolean
---@field m_bInDevelopment boolean
---@field m_bStartTrained boolean
---@field m_iMaxLevel integer
---@field m_nAbilityPointsCost integer
---@field m_nAbillityUnlocksCost integer
---@field m_iUpdateTime integer
---@field m_eAbilityTargetingLocation EAbilityTargetingLocation_t
---@field m_eAbilityTargetingShape EAbilityTargetingShape_t
---@field m_flTargetingConeAngle number
---@field m_flTargetingConeHalfWidth number
---@field m_bIncludeExtra2DCone boolean
---@field m_bUseCameraOffsetsForCone boolean
---@field m_bCollectNearbyTargetsWithCone boolean
---@field m_flNearbySweepOffset number
---@field m_flNearbySweepRadius number
---@field m_bTargetingPreviewDesaturatesScreen boolean
---@field m_eAbilityActivation integer
---@field m_flToggleOffDelay number
---@field m_TriggerButtonPreReqButton InputBitMask_t
---@field m_TriggerButtonOverride InputBitMask_t
---@field m_eAbilitySpectatePriority integer
---@field m_IncompatibleFilter raw_ptr
---@field m_nAbilityTargetTypes integer
---@field m_nAbilityTargetFlags integer
---@field m_eTargettingLOSCheck ELOSCheck
---@field m_TargetAbilityEffectsToApply integer
---@field m_flBossDamageScale number
---@field m_bShowTargetingPreviewWhileChanneling boolean
---@field m_bShowTargetingPreviewWhileCasting boolean
---@field m_projectileInfo raw_ptr
---@field m_deploymentInfo raw_ptr
---@field m_mapDependentAbilities raw_ptr
---@field m_bSuppressOutOfCombatOnCast boolean
---@field m_bSuppressOutOfCombatWhileChanneling boolean
---@field m_AbilityTooltipDetails raw_ptr
---@field m_strCSSClass string
---@field m_strAbilityImage CPanoramaImageName
---@field m_HUDPanel raw_ptr
---@field m_bShowInPassiveItemsArea boolean
---@field m_bForceHideHUDPanel boolean
---@field m_bForceShowHUDPanel boolean
---@field m_bUsesFlightControls boolean
---@field m_strFlyUpLocString string
---@field m_strFlyDownLocString string
---@field m_strSubCastUICSSClass string
---@field m_sCustomStackLabel string
---@field m_sCustomTooltipID string
---@field m_bCustomTooltipInteractive boolean
---@field m_additionalAbilities raw_ptr
---@field m_strSecondaryStatName string
---@field m_strCastButtonLocToken string
---@field m_strAltCastButtonLocToken string
---@field m_cameraSequenceCastStart raw_ptr
---@field m_bEndCastStartSequenceOnCastComplete boolean
---@field m_cameraSequenceCastComplete raw_ptr
---@field m_cameraSequenceChannelStart raw_ptr
---@field m_bEndChannelStartSequenceOnChannelComplete boolean
---@field m_strPreviewParticleEffectConfig string
---@field m_bUseSatShapesOnPreview boolean
---@field m_mapCastEventParticles integer
---@field m_bPlayMeepMop boolean
---@field m_cosmeticInfo raw_ptr
