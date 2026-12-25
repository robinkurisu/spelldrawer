---@meta
-- Generated file. Do not edit.

---A subscription slot for one named event. Obtained by indexing the global callback table with the event's name, for example callback.on_frame.
---@class callback_reg
callback_reg = {}

---Registers a function to run whenever this event fires. Calling this again with a different function adds another subscriber; it does not replace the previous one.
---@param callback function Called with the event's own arguments each time it fires.
function callback_reg:set(callback) end

---Removes a previously registered function from this event so it stops being called.
---@param callback function The exact function value passed to a matching set call.
function callback_reg:unset(callback) end

callback = {}

---Fires once, after every loaded script has finished running its top-level code.
---Context: Registered via callback.on_scripts_loaded:set(...); never called directly.
---@class callback_on_scripts_loaded_callback_reg : callback_reg
---@field set fun(self: callback_on_scripts_loaded_callback_reg, callback: fun())
---@field unset fun(self: callback_on_scripts_loaded_callback_reg, callback: fun())

---@type callback_on_scripts_loaded_callback_reg
callback.on_scripts_loaded = {}

---Fires once per command, before the command is built.
---Context: Registered via callback.on_pre_createmove:set(...); never called directly.
---@class callback_on_pre_createmove_callback_reg : callback_reg
---@field set fun(self: callback_on_pre_createmove_callback_reg, callback: fun(cmd: CUserCmd))
---@field unset fun(self: callback_on_pre_createmove_callback_reg, callback: fun(cmd: CUserCmd))

---@type callback_on_pre_createmove_callback_reg
callback.on_pre_createmove = {}

---Fires once per command, between on_pre_createmove and on_post_createmove.
---Context: Registered via callback.on_createmove:set(...); never called directly.
---@class callback_on_createmove_callback_reg : callback_reg
---@field set fun(self: callback_on_createmove_callback_reg, callback: fun(cmd: CUserCmd))
---@field unset fun(self: callback_on_createmove_callback_reg, callback: fun(cmd: CUserCmd))

---@type callback_on_createmove_callback_reg
callback.on_createmove = {}

---Fires when a target is selected for the command being built.
---Context: Registered via callback.on_target_acquired:set(...); never called directly.
---@class callback_on_target_acquired_callback_reg : callback_reg
---@field set fun(self: callback_on_target_acquired_callback_reg, callback: fun(cmd: CUserCmd, target: entity))
---@field unset fun(self: callback_on_target_acquired_callback_reg, callback: fun(cmd: CUserCmd, target: entity))

---@type callback_on_target_acquired_callback_reg
callback.on_target_acquired = {}

---Fires once per command, after on_createmove has run for it.
---Context: Registered via callback.on_post_createmove:set(...); never called directly.
---@class callback_on_post_createmove_callback_reg : callback_reg
---@field set fun(self: callback_on_post_createmove_callback_reg, callback: fun(cmd: CUserCmd))
---@field unset fun(self: callback_on_post_createmove_callback_reg, callback: fun(cmd: CUserCmd))

---@type callback_on_post_createmove_callback_reg
callback.on_post_createmove = {}

---Fires once per frame.
---Context: Registered via callback.on_frame:set(...); never called directly.
---@class callback_on_frame_callback_reg : callback_reg
---@field set fun(self: callback_on_frame_callback_reg, callback: fun())
---@field unset fun(self: callback_on_frame_callback_reg, callback: fun())

---@type callback_on_frame_callback_reg
callback.on_frame = {}

---Fires once per frame, while it is legal to issue drawing calls.
---Context: Registered via callback.on_draw:set(...); never called directly.
---@class callback_on_draw_callback_reg : callback_reg
---@field set fun(self: callback_on_draw_callback_reg, callback: fun())
---@field unset fun(self: callback_on_draw_callback_reg, callback: fun())

---@type callback_on_draw_callback_reg
callback.on_draw = {}

---Fires once when a new entity becomes known to scripts.
---Context: Registered via callback.on_add_entity:set(...); never called directly.
---@class callback_on_add_entity_callback_reg : callback_reg
---@field set fun(self: callback_on_add_entity_callback_reg, callback: fun(entity: entity))
---@field unset fun(self: callback_on_add_entity_callback_reg, callback: fun(entity: entity))

---@type callback_on_add_entity_callback_reg
callback.on_add_entity = {}

---Fires when an entity begins playing a new animation clip.
---Context: Registered via callback.on_animation_start:set(...); never called directly.
---@class callback_on_animation_start_callback_reg : callback_reg
---@field set fun(self: callback_on_animation_start_callback_reg, callback: fun(entity: entity, clip: lua_anim_data_t))
---@field unset fun(self: callback_on_animation_start_callback_reg, callback: fun(entity: entity, clip: lua_anim_data_t))

---@type callback_on_animation_start_callback_reg
callback.on_animation_start = {}

---Fires when an entity's animation clip finishes playing.
---Context: Registered via callback.on_animation_end:set(...); never called directly.
---@class callback_on_animation_end_callback_reg : callback_reg
---@field set fun(self: callback_on_animation_end_callback_reg, callback: fun(entity: entity, clip: lua_anim_data_t))
---@field unset fun(self: callback_on_animation_end_callback_reg, callback: fun(entity: entity, clip: lua_anim_data_t))

---@type callback_on_animation_end_callback_reg
callback.on_animation_end = {}

---Fires for an entity that was not fully ready when on_add_entity ran for it, once its data becomes available. Most entities never trigger this event; they are fully reported by on_add_entity alone.
---Context: Registered via callback.on_late_add_entity:set(...); never called directly.
---@class callback_on_late_add_entity_callback_reg : callback_reg
---@field set fun(self: callback_on_late_add_entity_callback_reg, callback: fun(entity: entity))
---@field unset fun(self: callback_on_late_add_entity_callback_reg, callback: fun(entity: entity))

---@type callback_on_late_add_entity_callback_reg
callback.on_late_add_entity = {}

---Fires once when an entity is removed. The entity stops resolving to valid data once this callback returns.
---Context: Registered via callback.on_remove_entity:set(...); never called directly.
---@class callback_on_remove_entity_callback_reg : callback_reg
---@field set fun(self: callback_on_remove_entity_callback_reg, callback: fun(entity: entity))
---@field unset fun(self: callback_on_remove_entity_callback_reg, callback: fun(entity: entity))

---@type callback_on_remove_entity_callback_reg
callback.on_remove_entity = {}

---Fires once per frame processing stage, before that stage's work begins.
---Context: Registered via callback.on_pre_framestage:set(...); never called directly.
---@class callback_on_pre_framestage_callback_reg : callback_reg
---@field set fun(self: callback_on_pre_framestage_callback_reg, callback: fun(stage: integer))
---@field unset fun(self: callback_on_pre_framestage_callback_reg, callback: fun(stage: integer))

---@type callback_on_pre_framestage_callback_reg
callback.on_pre_framestage = {}

---Fires once per frame processing stage, after that stage's work completes.
---Context: Registered via callback.on_post_framestage:set(...); never called directly.
---@class callback_on_post_framestage_callback_reg : callback_reg
---@field set fun(self: callback_on_post_framestage_callback_reg, callback: fun(stage: integer))
---@field unset fun(self: callback_on_post_framestage_callback_reg, callback: fun(stage: integer))

---@type callback_on_post_framestage_callback_reg
callback.on_post_framestage = {}

---Fires when a network message is received.
---Context: Registered via callback.on_received_net_message:set(...); never called directly.
---@class callback_on_received_net_message_callback_reg : callback_reg
---@field set fun(self: callback_on_received_net_message_callback_reg, callback: fun(id: integer, msg: userdata))
---@field unset fun(self: callback_on_received_net_message_callback_reg, callback: fun(id: integer, msg: userdata))

---@type callback_on_received_net_message_callback_reg
callback.on_received_net_message = {}

---Fires before a network message is sent.
---Context: Registered via callback.on_send_net_message:set(...); never called directly.
---@class callback_on_send_net_message_callback_reg : callback_reg
---@field set fun(self: callback_on_send_net_message_callback_reg, callback: fun(id: integer, msg: userdata): boolean?)
---@field unset fun(self: callback_on_send_net_message_callback_reg, callback: fun(id: integer, msg: userdata): boolean?)

---@type callback_on_send_net_message_callback_reg
callback.on_send_net_message = {}

---Fires before a Game Coordinator message is sent.
---Context: Registered via callback.on_send_gc_message:set(...); never called directly.
---@class callback_on_send_gc_message_callback_reg : callback_reg
---@field set fun(self: callback_on_send_gc_message_callback_reg, callback: fun(msg_id: integer, msg: userdata, msg_size: integer): boolean?)
---@field unset fun(self: callback_on_send_gc_message_callback_reg, callback: fun(msg_id: integer, msg: userdata, msg_size: integer): boolean?)

---@type callback_on_send_gc_message_callback_reg
callback.on_send_gc_message = {}

---Fires when a Game Coordinator message is received.
---Context: Registered via callback.on_receive_gc_message:set(...); never called directly.
---@class callback_on_receive_gc_message_callback_reg : callback_reg
---@field set fun(self: callback_on_receive_gc_message_callback_reg, callback: fun(msg_id: integer, msg: userdata, msg_size: integer): boolean?)
---@field unset fun(self: callback_on_receive_gc_message_callback_reg, callback: fun(msg_id: integer, msg: userdata, msg_size: integer): boolean?)

---@type callback_on_receive_gc_message_callback_reg
callback.on_receive_gc_message = {}

---Argument passed to on_particle_create.
---@class particle_create_event
---@field entity entity? Entity the particle system is attached to, nil when absent or unavailable.
---@field entity_for_modifiers entity? Entity used to resolve modifier-driven properties, nil when absent or unavailable.
---@field index integer Index identifying this particle system instance.
---@field is_local boolean Always false; only server-created particle systems are reported.
---@field name string Particle resource path, empty when unavailable.
---@field hash integer Numeric particle name hash.

---Fires when creation of a server particle system is received.
---Fires before subsequent control-point updates in the same received stream. Locally created particle systems are not reported.
---Context: Registered via callback.on_particle_create:set(...); never called directly.
---Note: Event data is valid only during this callback.
---@class callback_on_particle_create_callback_reg : callback_reg
---@field set fun(self: callback_on_particle_create_callback_reg, callback: fun(event: particle_create_event))
---@field unset fun(self: callback_on_particle_create_callback_reg, callback: fun(event: particle_create_event))

---@type callback_on_particle_create_callback_reg
callback.on_particle_create = {}

---Argument passed to on_particle_update.
---@class particle_update_event
---@field entity entity? Entity the particle system is attached to, nil when it has none.
---@field index integer Index identifying this particle system instance.
---@field attach_type Enum.ParticleAttachment Attachment mode being used.
---@field attachment integer Attachment point index used together with attach_type.
---@field include_wearables boolean Whether attached wearables are included.
---@field control_point integer Control point index being updated.
---@field position Vector Fallback position for the control point; only meaningful when has_position is true.
---@field has_position boolean Whether this update includes a fallback position.

---Fires when a particle system's control point is updated.
---Context: Registered via callback.on_particle_update:set(...); never called directly.
---Note: Event data is valid only during this callback.
---@class callback_on_particle_update_callback_reg : callback_reg
---@field set fun(self: callback_on_particle_update_callback_reg, callback: fun(event: particle_update_event))
---@field unset fun(self: callback_on_particle_update_callback_reg, callback: fun(event: particle_update_event))

---@type callback_on_particle_update_callback_reg
callback.on_particle_update = {}

---Argument passed to on_particle_update_transform.
---@class particle_update_transform_event
---@field index integer Index identifying this particle system instance.
---@field control_point integer Control point index being updated.
---@field interpolation_interval number Interval in seconds used to interpolate towards the new transform.
---@field position Vector Updated position for the control point; only meaningful when has_position is true.
---@field orientation Angle Updated orientation in degrees; only meaningful when has_orientation is true.
---@field has_position boolean Whether this update includes a position.
---@field has_orientation boolean Whether this update includes an orientation.

---Fires when a particle system's control point transform is updated.
---Check has_position and has_orientation before using their respective values.
---Context: Registered via callback.on_particle_update_transform:set(...); never called directly.
---Note: Event data is valid only during this callback.
---@class callback_on_particle_update_transform_callback_reg : callback_reg
---@field set fun(self: callback_on_particle_update_transform_callback_reg, callback: fun(event: particle_update_transform_event))
---@field unset fun(self: callback_on_particle_update_transform_callback_reg, callback: fun(event: particle_update_transform_event))

---@type callback_on_particle_update_transform_callback_reg
callback.on_particle_update_transform = {}

---Argument passed to on_particle_destroy.
---@class particle_destroy_event
---@field index integer Index identifying the particle system instance no longer being tracked.
---@field destroy_immediately boolean Whether immediate removal was requested; false does not distinguish release from non-immediate destruction.
---@field released boolean True when the index is released without stopping the effect; false for an explicit destruction request.

---Fires when a particle system is destroyed or released and its instance is no longer tracked.
---When released is true, the index is relinquished without stopping the effect; this does not signal attack cancellation. When released is false, destruction was requested. Check released to distinguish these cases: destroy_immediately being false alone does not distinguish them. Existing particles may remain visible after release or non-immediate destruction.
---Context: Registered via callback.on_particle_destroy:set(...); never called directly.
---Note: Event data is valid only during this callback.
---@class callback_on_particle_destroy_callback_reg : callback_reg
---@field set fun(self: callback_on_particle_destroy_callback_reg, callback: fun(event: particle_destroy_event))
---@field unset fun(self: callback_on_particle_destroy_callback_reg, callback: fun(event: particle_destroy_event))

---@type callback_on_particle_destroy_callback_reg
callback.on_particle_destroy = {}

---Fires when a modifier is added to an entity.
---Context: Registered via callback.on_add_modifier:set(...); never called directly.
---@class callback_on_add_modifier_callback_reg : callback_reg
---@field set fun(self: callback_on_add_modifier_callback_reg, callback: fun(modifier: modifier, target: entity?, owner: entity?))
---@field unset fun(self: callback_on_add_modifier_callback_reg, callback: fun(modifier: modifier, target: entity?, owner: entity?))

---@type callback_on_add_modifier_callback_reg
callback.on_add_modifier = {}

---Fires when a modifier is removed from an entity.
---Context: Registered via callback.on_remove_modifier:set(...); never called directly.
---@class callback_on_remove_modifier_callback_reg : callback_reg
---@field set fun(self: callback_on_remove_modifier_callback_reg, callback: fun(modifier: modifier, target: entity?))
---@field unset fun(self: callback_on_remove_modifier_callback_reg, callback: fun(modifier: modifier, target: entity?))

---@type callback_on_remove_modifier_callback_reg
callback.on_remove_modifier = {}

---Argument passed to on_key_event.
---@class key_event_data
---@field key Enum.ButtonCode Button code the event refers to.
---@field event Enum.KeyEvent Kind of event that occurred.

---Fires on a keyboard or mouse button and scroll event.
---Context: Registered via callback.on_key_event:set(...); never called directly.
---Note: Event data is valid only during this callback.
---@class callback_on_key_event_callback_reg : callback_reg
---@field set fun(self: callback_on_key_event_callback_reg, callback: fun(event: key_event_data): boolean?)
---@field unset fun(self: callback_on_key_event_callback_reg, callback: fun(event: key_event_data): boolean?)

---@type callback_on_key_event_callback_reg
callback.on_key_event = {}

---Argument passed to on_bullet_create.
---@class bullet_create_event
---@field shooter entity? Entity that fired the bullet, nil when there is none.
---@field weapon_name string Name of the weapon that fired the bullet.
---@field start_pos Vector Position the bullet was fired from.
---@field direction Vector Direction the bullet travels in.
---@field weapon raw_ptr Handle to the firing weapon's data.

---Fires when a bullet is created.
---Context: Registered via callback.on_bullet_create:set(...); never called directly.
---Note: Event data is valid only during this callback.
---@class callback_on_bullet_create_callback_reg : callback_reg
---@field set fun(self: callback_on_bullet_create_callback_reg, callback: fun(event: bullet_create_event))
---@field unset fun(self: callback_on_bullet_create_callback_reg, callback: fun(event: bullet_create_event))

---@type callback_on_bullet_create_callback_reg
callback.on_bullet_create = {}

---Argument passed to on_start_sound.
---@class start_sound_event
---@field source entity? Entity the sound is associated with, nil when there is none.
---@field source_entity_index integer Index of the entity associated with the sound.
---@field soundevent_hash integer Numeric hash identifying the sound event.
---@field soundevent_guid integer Id identifying this particular sound instance.
---@field seed integer Random seed used for this sound instance.
---@field start_time number Start time value associated with the sound.
---@field position Vector? World position of the sound, nil when it has none.

---Fires when a sound starts playing.
---Context: Registered via callback.on_start_sound:set(...); never called directly.
---Note: Event data is valid only during this callback.
---@class callback_on_start_sound_callback_reg : callback_reg
---@field set fun(self: callback_on_start_sound_callback_reg, callback: fun(event: start_sound_event))
---@field unset fun(self: callback_on_start_sound_callback_reg, callback: fun(event: start_sound_event))

---@type callback_on_start_sound_callback_reg
callback.on_start_sound = {}
