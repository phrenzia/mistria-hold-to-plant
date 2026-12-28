// Mistria Hold to Plant
//
// Keep the button down with seeds in your hand, and every free square of soil you point at gets one, also while
// you walk. The planting itself is the game's own step, so seeds, skill points, energy and perks are the same.
// Only the short animation that stops you is left out.
//
// Holding the button you use things with does the same for harvesting: every ripe plant you come close to is
// picked, one after the other, with the game's own harvest step.

#macro HOLDPLANT_VERSION "0.2.0"
#macro HOLDPLANT_NAME "holdplant"
// Frames the button has to be down before it counts as holding, so one click stays one seed.
#macro HOLDPLANT_WAIT 12

function holdplant_rt() {
    if (global[$ "__holdplant"] == undefined) { global.__holdplant = { registered: false, on: undefined, held: 0, passed: [], harvest: true, use_held: 0 }; }
    return global.__holdplant;
}
function holdplant_register_callbacks() {
    var _rt = holdplant_rt();
    if (_rt.registered) { return; }
    _rt.registered = true;
    mmapi_guard("items.use_guard", holdplant_guard);
    mmapi_register(holdplant_tick);
    mmapi_register(holdplant_harvest_tick);
}
// Settings in mod_data/holdplant/holdplant.json
function holdplant_on() {
    var _rt = holdplant_rt();
    if (_rt.on == undefined) {
        var _src = mmapi_config_read_valid(HOLDPLANT_NAME, 1);
        var _c = { hold_to_plant: mmapi_config_bool(_src, "hold_to_plant", true), hold_to_harvest: mmapi_config_bool(_src, "hold_to_harvest", true) };
        mmapi_config_write(HOLDPLANT_NAME, 1, _c);
        _rt.on = _c.hold_to_plant;
        _rt.harvest = _c.hold_to_harvest;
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

// ---- harvesting ----
// Ripe crops, wild plants, berry bushes and trees with fruit on them. Nothing else, so holding the button never
// opens, talks or shakes. The Magic Key stays with the game here too.
function holdplant_ripe(_node) {
    if (_node == undefined || _node.object_id == undefined || _node.object_id == ObjectId.MagicKey) { return false; }
    switch (object_id_to_object_category(_node.object_id)) {
        case ObjectCategory.Crop: case ObjectCategory.Bush: return can_interact(_node);
        case ObjectCategory.Tree: return _node.has_fruit == true && can_interact(_node);
        default: return false;
    }
}
// On foot, riding or swimming, with nothing else going on: the moments in which the game itself lets you harvest.
function holdplant_can_harvest() {
    if (!instance_exists(Game) || !instance_exists(obj_ari) || GRID == undefined || ARI == undefined || game_paused() || MIST.is_running()) { return false; }
    if (!matches(obj_ari.fsm.current_state_id(), PlayerState.Default, PlayerState.MountDefault, PlayerState.Swim) || obj_ari.fsm.next_state != undefined) { return false; }
    return ARI.held_animal_id == undefined;
}
// The press itself is the game's. After that, whatever the game would pick next is picked without another press.
function holdplant_harvest_tick() {
    var _rt = holdplant_rt();
    holdplant_on();                                                   // reads the settings the first time
    if (!_rt.harvest || !holdplant_can_harvest() || !INPUT.check(InputId.Interact)) { _rt.use_held = 0; return; }
    _rt.use_held++;
    if (_rt.use_held < HOLDPLANT_WAIT) { return; }
    var _near = find_nearest_interactable(obj_ari.collision_list, obj_ari);
    if (_near == undefined || !holdplant_ripe(_near[$ "node"])) { return; }
    var _pick = _near.attempt_interact(true);
    if (_pick != undefined) { _pick(); }
}

mmapi_mod_declare(HOLDPLANT_NAME, HOLDPLANT_VERSION);
holdplant_register_callbacks();
