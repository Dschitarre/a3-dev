// GunGame lobby params (placed after the Map param, see Description.ext).
// mapSize/weather/startTime/timeMultiplier*/skipNight/thirdPerson/aiSkill come from common\config.hpp.
CMN_PARAM_MAP_SIZE
class teamMode {
    title = "Mode";
    values[] = {0, 1};
    texts[] = {"Free for all", "Team GunGame (two teams, shared ladder)"};
    default = 0;
};
class ai {
    title = "AI Amount";
    values[] = {0, 1, 2, 4, 6, 8, 10, 12, 16, 20, 24, 32, 40, 50};
    texts[] = {"Auto (zone size)", "Off", "Fill up to 2", "Fill up to 4", "Fill up to 6", "Fill up to 8", "Fill up to 10", "Fill up to 12", "Fill up to 16", "Fill up to 20", "Fill up to 24", "Fill up to 32", "Fill up to 40", "Fill up to 50"};
    default = 0;
};
CMN_PARAM_AI_SKILL
CMN_PARAM_FRIENDLY_FIRE
class ladderTheme {
    title = "Weapons";
    values[] = {0, 1, 2, 3, 4, 5};
    texts[] = {"Mixed", "Assault rifles", "Sniper rifles", "Machine guns", "Close quarters (SMGs, shotguns, pistols)", "Pistols"};
    default = 0;
};
class ladderLength {
    title = "Ladder length";
    values[] = {0, 1, 2};
    texts[] = GG_LADDER_LENGTH_TEXTS; // GG\weaponList.hpp of the map
    default = 0;
};
// 0 Auto: by the ladder, the units and the zone size (GG_fnc_autoTimeLimit); -1 Disabled; else minutes
class timeLimit {
    title = "Time limit (the leader wins)";
    values[] = {0, -1, 5, 10, 15, 20, 30, 45};
    texts[] = {"Auto (ladder, units and map size)", "Disabled", "5 minutes", "10 minutes", "15 minutes", "20 minutes", "30 minutes", "45 minutes"};
    default = 0;
};
class killsPerStage {
    title = "Kills per weapon";
    values[] = {1, 2, 3};
    texts[] = {"1", "2", "3"};
    default = 1;
};
CMN_PARAM_SKIP_NIGHT
CMN_PARAM_START_TIME
CMN_PARAM_TIME_MULTIPLIER_DAY(3)
CMN_PARAM_TIME_MULTIPLIER_NIGHT
CMN_PARAM_WEATHER
CMN_PARAM_THIRD_PERSON
CMN_PARAM_KILL_CAM
CMN_PARAM_VOTE_TIME
