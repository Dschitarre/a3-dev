// GunGame map and play zone (server and client): the map choice (fixed, random or voted), map setup from mapData[]
// (GG\maps\mapData<map>.hpp) and keeping the player inside the zone.

GG_var_mapSizeIndex = 7;            // position of the size category in a mapData[] row
GG_var_mapSizePlayerLimits = [6, 15];   // mapSize Auto: up to 6 players small zones, up to 15 medium, more large

// server: zones of the size the mapSize param asks for
GG_fnc_mapsOfWantedSize = {
    [GG_var_mapSizeIndex, GG_var_mapSizePlayerLimits] call CMN_fnc_mapsOfWantedSize
};

// ---- map choice (server) ----
// Map param: 0 Random (of the wanted size), -1 Voting, v > 0 row v - 1 of mapData[]. Every round is one mission; with
// Voting the players vote for its map at its start (GG_fnc_runStartMapVote).

GG_var_mapSettingVoting = -1;

// Map param text of row _mapIndex of mapData[]
GG_fnc_mapName = {
    params ["_mapIndex"];

    private _param = missionConfigFile >> "Params" >> "Map";

    (getArray (_param >> "texts")) select ((getArray (_param >> "values")) find (_mapIndex + 1))
};

// map of this mission: the fixed map, else a random map of the wanted size; with Voting only until the vote at the
// start (GG_var_startMapVote, GG_fnc_runStartMapVote)
GG_fnc_initialMapIndex = {
    private _mapSetting = "Map" call BIS_fnc_getParamValue;
    GG_var_startMapVote = _mapSetting == GG_var_mapSettingVoting;

    if (_mapSetting > 0) exitWith {_mapSetting - 1};

    selectRandom (call GG_fnc_mapsOfWantedSize)
};

// scheduled: vote between all maps; returns the row of mapData[]
GG_fnc_voteMap = {
    params ["_title", "_duration"];

    private _mapData = getArray (missionConfigFile >> "mapData");
    private _maps = [];

    for "_i" from 0 to (count _mapData - 1) do {
        _maps pushBack _i;
    };

    private _options = _maps apply {[_x] call GG_fnc_mapName};
    private _places = _maps apply {[_mapData select _x] call CMN_fnc_mapRowPlace};

    _maps select ([_title, _options, _duration, true, false, _places] call CMN_fnc_runVote)
};

/*
    Scheduled, GG_var_startMapVote: no fight (GG_var_ended) until a player has loaded and the players voted for the map
    of the round, then the round starts on it.
*/
GG_fnc_runStartMapVote = {
    waitUntil {
        sleep 1;
        (allPlayers findIf {!(_x isKindOf "HeadlessClient_F") && {!(_x getVariable ["CMN_var_isLoading", true])}}) != -1
    };

    // voteTime param; it runs the whole time (players still loading vote too)
    private _mapIndex = ["Map of the round", "voteTime" call BIS_fnc_getParamValue] call GG_fnc_voteMap;

    if (_mapIndex != GG_var_mapIndex) then {
        [_mapIndex] call GG_fnc_applyMap;
    };

    GG_var_ended = false;
    publicVariable "GG_var_ended";
    call GG_fnc_refreshLeaderBoardServer;
    [] spawn GG_fnc_runTimeLimit;
};

// server: play zone and cover map of row _mapIndex of mapData[]; the AI amount follows the zone size
GG_fnc_applyMap = {
    params ["_mapIndex"];

    private _mapRow = (getArray (missionConfigFile >> "mapData")) select _mapIndex;

    ([missionNamespace getVariable ["GG_var_coverMap", objNull], "GG_var_playZone", _mapRow] call CMN_fnc_applyPlayZone) params ["_maxZoneSize", "_zoneArea"];

    GG_var_mapIndex = _mapIndex;
    GG_var_maxZoneSize = _maxZoneSize;
    GG_var_mapArea = _zoneArea;
    publicVariable "GG_var_maxZoneSize";

    call GG_fnc_updateWantedUnitAmount;
};

// client: a player who stepped out of the zone is put back to his last position inside, however far he got
GG_fnc_playZoneLoop = {
    waitUntil {
        if (alive player) then {
            if (player inArea "GG_var_playZone") then {
                player setVariable ["GG_var_lastPos", getPosATL player];
            } else {
                private _lastPos = player getVariable ["GG_var_lastPos", []];

                if (_lastPos isNotEqualTo [] && {_lastPos inArea "GG_var_playZone"}) then {
                    player setPosATL _lastPos;
                    player setVelocity [0, 0, 0];
                };
            };
        };

        sleep 0.01;
        false
    };
};
