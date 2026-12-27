// Mistria Hold to Plant
//
// Keep the button down with seeds in your hand, and every free square of soil you point at gets one, also while
// you walk. The planting itself is the game's own step, so seeds, skill points, energy and perks are the same.
// Only the short animation that stops you is left out.

#macro HOLDPLANT_VERSION "0.1.0"
#macro HOLDPLANT_NAME "holdplant"
// Frames the button has to be down before it counts as holding, so one click stays one seed.
#macro HOLDPLANT_WAIT 12

function holdplant_rt() {
    if (global[$ "__holdplant"] == undefined) { global.__holdplant = { registered: false, on: undefined, held: 0, passed: [] }; }
    return global.__holdplant;
}
function holdplant_register_callbacks() {
    var _rt = holdplant_rt();
    if (_rt.registered) { return; }
    _rt.registered = true;
    mmapi_guard("items.use_guard", holdplant_guard);
    mmapi_register(holdplant_tick);
}
// Setting in mod_data/holdplant/holdplant.json
function holdplant_on() {
    var _rt = holdplant_rt();
    if (_rt.on == undefined) {
        var _c = { hold_to_plant: mmapi_config_bool(mmapi_config_read_valid(HOLDPLANT_NAME, 1), "hold_to_plant", true) };
        mmapi_config_write(HOLDPLANT_NAME, 1, _c);
        _rt.on = _c.hold_to_plant;
    }
    return _rt.on;
}

// The seeds in your hand while you're free to plant, undefined at any other time. The Magic Key is planted too,
// but that's part of the story and stays with the game.
function holdplant_seeds() {
    if (!instance_exists(Game) || !instance_exists(obj_ari) || GRID == undefined || ARI == undefined || game_paused() || MIST.is_running()) { return undefined; }
    if (obj_ari.fsm.current_state_id() != PlayerState.Default || obj_ari.fsm.next_state != undefined) { return undefined; }
    if (ARI.held_animal_id != undefined || ARI.fire_breath_time > 0) { return undefined; }
    var _item = ARI.held_item();
    if (_item == undefined) { return undefined; }
    var _p = _item.prototype;
    if (_p.use == ItemUse.PlantSeed) { if (_p.crop_object == undefined || _p.crop_object == ObjectId.MagicKey) { return undefined; } }
    else if (_p.use != ItemUse.PlantGrass) { return undefined; }
    // out of energy: the game says so itself when you click
    if (_p.stamina_cost < 0 && ARI.get_stamina() <= 0) { return undefined; }
    return _item;
}
function holdplant_down(_item) {
    if (_item.prototype.use == ItemUse.PlantGrass) { return INPUT.check(place_object_input_id()); }
    return INPUT.check(InputId.UseToolCharged) || INPUT.check(InputId.UseToolRepeated);
}
function holdplant_walking() {
    var _in = obj_ari.fsm.current_state()[$ "input"];
    return _in != undefined && (_in.x != 0 || _in.y != 0);
}
function holdplant_fits(_item, _pos) {
    if (GRID.try_node_index_for_cell(_pos.x, _pos.y) == undefined || GRID.try_node_index_for_cell(_pos.x + 1, _pos.y + 1) == undefined) { return false; }
    return GRID.item_effects_node_at_cell(_pos.x, _pos.y, _item.prototype);
}
// Runs the game's own planting step, without going into the pose that comes with it.
function holdplant_plant(_item, _pos) {
    var _tool = obj_ari.fsm.states.get(PlayerState.Tool), _board = _tool.blackboard;
    _tool.live_item = _item;
    _tool.target_pos = _pos;
    _tool.cached_cardinal = obj_ari.cardinal;
    _board.set("remove_item_at", ARI.held_item_index);
    if (_item.prototype.use == ItemUse.PlantGrass) { _tool.sapling(); } else { _tool.sow(_pos); }
    _board.try_take("remove_item_at");
}
function holdplant_spot(_item) {
    var _c = obj_ari.cell_select;
    return _item.prototype.use == ItemUse.PlantGrass ? Vec2((_c.x div 2) * 2, (_c.y div 2) * 2) : _c.clone();
}

// The game is about to use what's in your hand. When you click while walking, plant without stopping.
// Standing still, the click stays the game's own, and with the Superb Sower perk holding still charges up.
function holdplant_guard(_used) {
    if (!holdplant_on()) { return undefined; }
    var _item = holdplant_seeds();
    if (_item == undefined || _item != _used || !holdplant_walking()) { return undefined; }
    var _pos = holdplant_spot(_item);
    if (holdplant_fits(_item, _pos)) { holdplant_plant(_item, _pos); }
    else if (holdplant_rt().held <= 1) { TANGO.play(fiddle_get("tool_fx/seed").invalid_sfx, _pos.x * 8, _pos.y * 8); }
    return false;
}
function holdplant_tick() {
    var _rt = holdplant_rt();
    if (!holdplant_on()) { return; }
    if (!instance_exists(Game) || !instance_exists(obj_ari) || game_paused()) { _rt.held = 0; _rt.passed = []; return; }
    // counted on while the first seed's own animation plays
    var _hand = ARI == undefined ? undefined : ARI.held_item();
    if (_hand == undefined || !matches(_hand.prototype.use, ItemUse.PlantSeed, ItemUse.PlantGrass) || !holdplant_down(_hand)) { _rt.held = 0; _rt.passed = []; return; }
    _rt.held++;
    var _item = holdplant_seeds();
    if (_item == undefined) { _rt.passed = []; return; }              // on the way to another area, for one
    var _pos = holdplant_spot(_item), _n = array_length(_rt.passed);
    // a click or a hold? Until that's clear, remember the squares you pass, so running doesn't leave gaps
    if (_n == 0 || _rt.passed[_n - 1].x != _pos.x || _rt.passed[_n - 1].y != _pos.y) { array_push(_rt.passed, _pos); }
    if (_rt.held < HOLDPLANT_WAIT) { return; }
    for (var _i = 0; _i < array_length(_rt.passed); _i++) {
        _item = holdplant_seeds();                                    // the last seed may just have gone
        if (_item == undefined) { break; }
        if (holdplant_fits(_item, _rt.passed[_i])) { holdplant_plant(_item, _rt.passed[_i]); }
    }
    _rt.passed = [];
}

mmapi_mod_declare(HOLDPLANT_NAME, HOLDPLANT_VERSION);
holdplant_register_callbacks();
