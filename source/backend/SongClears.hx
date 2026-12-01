package backend;

/**
 * Remembers which songs the player has finished at least once (any difficulty), in the save file.
 * Botplay, practice mode and chart editor playtests don't count.
 * Used by the Stories page ("unlockSong") and available to Lua via
 *   getPropertyFromClass('backend.SongClears', ...) or the isCleared helper below.
 */
class SongClears
{
	static var cleared:Map<String, Bool> = null;

	static function load():Void
	{
		if(cleared != null) return;
		cleared = (FlxG.save.data.bnsynSongClears != null) ? FlxG.save.data.bnsynSongClears : new Map<String, Bool>();
	}

	/** Song names are compared the way Psych names song folders ("Phantom Score" == "phantom-score"). */
	public static function isCleared(song:String):Bool
	{
		if(song == null || song.length == 0) return false;
		load();
		return cleared.get(Paths.formatToSongPath(song)) == true;
	}

	public static function markCleared(song:String):Void
	{
		if(song == null || song.length == 0) return;
		load();
		var key:String = Paths.formatToSongPath(song);
		if(cleared.get(key) == true) return;
		cleared.set(key, true);
		FlxG.save.data.bnsynSongClears = cleared;
		FlxG.save.flush();
	}
}
