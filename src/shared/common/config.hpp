// Shared TDM/GunGame lobby params as macros, so each mode keeps its own param order inside class Params.
// #include from Description.ext after ui\ui.hpp. Keep param class names and values[] stable (server.cfg sets Params
// by value); on/off params use 1 = feature on.

#define CMN_PARAM_WEATHER class weather { title = "Weather"; values[] = {0, 1, 2, 3, 4, 5}; texts[] = {"Dynamic", "Dynamic Foggy", "Sun", "Clouds", "Storm", "Rain"}; default = 0; };

#define CMN_PARAM_START_TIME class startTime { title = "Start Time"; values[] = {0, 1, 2, 3}; texts[] = {"Morning", "Noon", "Evening", "Night"}; default = 0; };

#define CMN_PARAM_TIME_MULTIPLIER_DAY(DEFAULT_VALUE) class timeMultiplierDay { title = "Time Multiplier (Day)"; values[] = {0, 1, 2, 3, 4, 5, 6}; texts[] = {"0.1", "1", "10", "20", "40", "80", "120"}; default = DEFAULT_VALUE; };

#define CMN_PARAM_TIME_MULTIPLIER_NIGHT class timeMultiplierNight { title = "Time Multiplier (Night)"; values[] = {0, 1, 2, 3, 4, 5, 6}; texts[] = {"0.1", "1", "10", "20", "40", "80", "120"}; default = 6; };

#define CMN_PARAM_SKIP_NIGHT class skipNight { title = "Skip Night"; values[] = {0, 1}; texts[] = {"Disabled", "Enabled"}; default = 0; };

#define CMN_PARAM_THIRD_PERSON class thirdPerson { title = "Third Person"; values[] = {0, 1, 2}; texts[] = {"Disabled", "Enabled", "Only Vehicles"}; default = 1; };

// read by CMN_fnc_isBlockedFriendlyFire (common\units.sqf): 0 no damage from team mates
#define CMN_PARAM_FRIENDLY_FIRE class friendlyFire { title = "Friendly Fire"; values[] = {0, 1, 2}; texts[] = {"Disabled", "Enabled", "Only Vehicles"}; default = 1; };

// seconds of a map vote (common\vote.sqf callers)
#define CMN_PARAM_VOTE_TIME class voteTime { title = "Map vote time"; values[] = {15, 30, 45, 60, 90}; texts[] = {"15 seconds", "30 seconds", "45 seconds", "60 seconds", "90 seconds"}; default = 30; };

// read by CMN_fnc_applyKillCamParam (common\world.sqf): 0 no kill cam, else the seconds it stays on the killer
#define CMN_PARAM_KILL_CAM class killCam { title = "Kill Cam"; values[] = {0, 3, 5, 8}; texts[] = {"Disabled", "3 seconds", "5 seconds", "8 seconds"}; default = 5; };

// read by CMN_fnc_mapsOfWantedSize (common\world.sqf): random maps and map vote candidates of this size
#define CMN_PARAM_MAP_SIZE class mapSize { title = "Map size"; values[] = {0, 1, 2, 3}; texts[] = {"Auto (by player count)", "Small", "Medium", "Large"}; default = 0; };

// the same with a fourth size, the whole map (modes with areas up to the whole island: Battle Royale); PDEFAULT 0 - 4
#define CMN_PARAM_MAP_SIZE_HUGE(PDEFAULT) class mapSize { title = "Map size"; values[] = {0, 1, 2, 3, 4}; texts[] = {"Auto (by player count)", "Small", "Medium", "Large", "Huge (whole map)"}; default = PDEFAULT; };

// read by CMN_fnc_aiSkillLevel (common\units.sqf); Normal is the skill range the modes always had
#define CMN_PARAM_AI_SKILL class aiSkill { title = "AI Skill"; values[] = {0, 1, 2}; texts[] = {"Easy", "Normal", "Hard"}; default = 1; };
