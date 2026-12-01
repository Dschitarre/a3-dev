// Team Deathmatch maps (server): map choice (fixed, random, alternating or voted), map vote, setup from mapData[]
// (TDM\maps\mapData<map>.hpp), cleanup between rounds. Row format of mapData[]: [coverMapPos, coverMapDir, coverMapSize,
// playZonePos, playZoneSize, playZoneDir, playZoneShape, respawnWestPos, respawnEastPos, westHQPos, eastHQPos,
// sizeCategory]; sizeCategory (mapSize param): 0 small (< 60000 m2), 1 medium (< 110000 m2), 2 large.

DM_var_zoneShrinkKeep = 0.6;        // each shrink step makes the zone this share of its size ...
DM_var_zoneMinSize = 15;            // ... down to these semi-axes (m); there it stays until the round ends
DM_var_zoneEdgeSpeed = 2.5;         // m/s the zone's edge moves at most (Normal): a player jogging with his weapon keeps up
DM_var_zoneBroadcastInterval = 0.25;
DM_var_playZonePollInterval = 0.25; // scan for units outside the zone (all units)
DM_var_mapSizeIndex = 11;           // position of the size category in a mapData[] row
DM_var_mapSizePlayerLimits = [4, 9];    // mapSize Auto: up to 4 players small zones, up to 9 medium, more large

// ---- map choice ----
// MapName param: 0 Alternating Maps, 1 One random map, -1 Voting, v >= 2 row v - 2 of mapData[]. Voting: the players
// vote for the map of the match during the warmup of every match.

DM_var_mapSettingVoting = -1;

// map of the warmup and the match; DM_var_warmupMapVote: the players vote for the map of the match during the warmup
DM_fnc_initMapsServer = {
    private _mapSetting = "MapName" call BIS_fnc_getParamValue;

    DM_var_alternatingMaps = _mapSetting == 0;
    DM_var_randomMapRotation = [];
    DM_var_warmupMapVote = _mapSetting == DM_var_mapSettingVoting;

    if (DM_var_alternatingMaps) exitWith {
        [] call DM_fnc_buildMapRotation;
    };

    [[_mapSetting - 2, selectRandom (call DM_fnc_mapsOfWantedSize)] select (_mapSetting < 2), false] call DM_fnc_applyMap;
};

// maps of the size the mapSize param asks for (Auto: by the players connected now)
DM_fnc_mapsOfWantedSize = {
    [DM_var_mapSizeIndex, DM_var_mapSizePlayerLimits] call CMN_fnc_mapsOfWantedSize
};

/*
    Alternating Maps: random maps of the wanted size. Every map is played twice (once per side), so about half of the
    possible rounds need a map each.
*/
DM_fnc_buildMapRotation = {
    private _remainingMaps = call DM_fnc_mapsOfWantedSize;
    private _rotationLength = 1 max floor ((DM_var_minPointsToWin + 1) / 2);

    DM_var_randomMapRotation = [];

    while {count DM_var_randomMapRotation < _rotationLength && {_remainingMaps isNotEqualTo []}} do {
        DM_var_randomMapRotation pushBack (_remainingMaps deleteAt floor random count _remainingMaps);
    };
};

// the maps of the warmup vote: all maps, [] when there is no choice
DM_fnc_mapVoteChoices = {
    private _choices = [];

    for "_i" from 0 to (count (getArray (missionConfigFile >> "mapData")) - 1) do {
        _choices pushBack _i;
    };

    [[], _choices] select (count _choices > 1)
};

// [position, size] of the play zones of map rows, for the vote camera
DM_fnc_mapPlaces = {
    params ["_mapIndices"];

    private _mapData = getArray (missionConfigFile >> "mapData");

    _mapIndices apply {[_mapData select _x] call CMN_fnc_mapRowPlace}
};

// MapName param text of row _mapIndex of mapData[]
DM_fnc_mapName = {
    params ["_mapIndex"];

    private _param = missionConfigFile >> "Params" >> "MapName";

    (getArray (_param >> "texts")) select ((getArray (_param >> "values")) find (_mapIndex + 2))
};

/*
    End of the warmup: the rotation (Alternating Maps) or the map of the match (One random map, the warmup vote) for
    the players now connected; _votedMap: the map the warmup vote chose, -1 without a vote.
*/
DM_fnc_applyWarmupMapChoice = {
    params ["_votedMap"];

    if (DM_var_alternatingMaps) exitWith {
        call DM_fnc_buildMapRotation;
    };

    if (_votedMap != -1) exitWith {
        [_votedMap, false] call DM_fnc_applyMap;
    };

    // One random map, or a warmup vote without a choice (a single map of the wanted size)
    if (("MapName" call BIS_fnc_getParamValue) == 1 || {DM_var_warmupMapVote}) then {
        [selectRandom (call DM_fnc_mapsOfWantedSize), false] call DM_fnc_applyMap;
    };
};

DM_fnc_applyMap = {
    params ["_mapIndex", "_switchedSides"];

    private _mapRow = (getArray (missionConfigFile >> "mapData")) select _mapIndex;
    _mapRow params ["", "", "", "_playZonePos", "_playZoneSize", "", "_playZoneShape", "_respawnWestPos", "_respawnEastPos", "_westHQPos", "_eastHQPos"];

    call DM_fnc_cleanUp;

    ([missionNamespace getVariable ["DM_var_coverMap", objNull], "DM_mrk_playZone", _mapRow] call CMN_fnc_applyPlayZone) params ["_maxZoneSize", "_zoneArea"];

    "respawn_west" setMarkerPos _respawnWestPos;
    "respawn_west" setMarkerDir (_respawnWestPos getDir _playZonePos);
    "respawn_east" setMarkerPos _respawnEastPos;
    "respawn_east" setMarkerDir (_respawnEastPos getDir _playZonePos);
    "DM_mrk_westHQ" setMarkerPos _westHQPos;
    "DM_mrk_eastHQ" setMarkerPos _eastHQPos;

    if (_switchedSides) then {
        call DM_fnc_switchSides;
    };

    DM_var_zoneStartSize = _playZoneSize;
    DM_var_zoneStartPos = _playZonePos;
    DM_var_maxZoneSize = _maxZoneSize;
    DM_var_zoneSize = _zoneArea;

    publicVariable "DM_var_maxZoneSize";

    [true] remoteExec ["DM_fnc_setToSpawn", (allPlayers select {!(_x isKindOf "HeadlessClient_F")}) select {alive _x && {simulationEnabled _x}}];
};

// [mapIndex, switchedSides] of the current round; every rotation map is played twice, once per side
DM_fnc_getCurrentMap = {
    private _roundIndex = (DM_var_roundNumber - 1) mod (2 * count DM_var_randomMapRotation);

    [DM_var_randomMapRotation select floor (_roundIndex / 2), _roundIndex mod 2 != 0]
};

// swaps the HQ and respawn markers of both sides
DM_fnc_switchSides = {
    {
        private _westMarker = format [_x, "west"];
        private _eastMarker = format [_x, "east"];
        private _westPos = getMarkerPos _westMarker;
        private _westDir = markerDir _westMarker;

        _westMarker setMarkerPos (getMarkerPos _eastMarker);
        _westMarker setMarkerDir (markerDir _eastMarker);
        _eastMarker setMarkerPos _westPos;
        _eastMarker setMarkerDir _westDir;
    } forEach ["DM_mrk_%1HQ", "respawn_%1"];
};

// removes wrecks, dropped gear, craters etc. and repairs the buildings around the play zone
DM_fnc_cleanUp = {
    private _debrisTypes = [
        "GroundWeaponHolder",
        "WeaponHolderSimulated",
        "#slop",
        "#mark",
        "#crateronvehicle",
        "#crater",
        "#track",
        "#objectdestructed",
        "#explosion"
    ];

    {
        {
            deleteVehicle _x;
        } forEach _x;
    } forEach ((_debrisTypes apply {allMissionObjects _x}) + [vehicles]);

    {
        if !(_x isKindOf "CAManBase" && {_x in playableUnits}) then {
            deleteVehicle _x;
        };
    } forEach allDead;

    private _zoneCenter = getMarkerPos "DM_mrk_playZone";
    private _radius = 1.5 * selectMax (getMarkerSize "DM_mrk_playZone");

    {
        _x setDamage 0;
        private _doorCount = getNumber (configFile >> "CfgVehicles" >> typeOf _x >> "numberofdoors");

        for "_i" from 1 to _doorCount do {
            _x animateSource [format ["Door_%1_sound_source", _i], 0];
        };
    } forEach (nearestObjects [_zoneCenter, [], _radius, true] + nearestTerrainObjects [_zoneCenter, [], _radius, false, true]);
};
