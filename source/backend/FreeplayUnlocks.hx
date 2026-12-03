package backend;

import states.StoryMenuState;

/**
 * Echoes of the Abyss - Freeplay sections (Indie Cross style)
 *
 * Sections: "story", "bonus", "nightmare" (set with "category" in a week JSON).
 *
 * Unlock rules:
 *  - STORY:     a week's songs unlock once that week is beaten in Story Mode.
 *  - BONUS:     unlock once their "linkedWeek" is beaten in Story Mode.
 *  - NIGHTMARE: unlock once their "linkedWeek" is beaten on Master
 *               (or that week's highest difficulty if it has no Master)
 *               AND every Bonus song linked to that week has been cleared (backend.SongClears).
 *
 * Practice mode, Botplay and chart editor playtests never count towards unlocks.
 */
class FreeplayUnlocks
{
	public static final SECTIONS:Array<String> = ['story', 'bonus', 'nightmare'];
	public static final TOP_DIFFICULTY:String = 'Master';

	// Week file name -> beaten on its top difficulty
	public static var weeksBeatenTop:Map<String, Bool> = new Map<String, Bool>();
	// Nightmare week file name -> unlock already announced to the player
	public static var nightmareSeen:Map<String, Bool> = new Map<String, Bool>();

	static var loaded:Bool = false;
	public static function load()
	{
		if(loaded) return;
		loaded = true;
		if(FlxG.save.data.eotaWeeksBeatenTop != null) weeksBeatenTop = FlxG.save.data.eotaWeeksBeatenTop;
		if(FlxG.save.data.eotaNightmareSeen != null) nightmareSeen = FlxG.save.data.eotaNightmareSeen;
	}

	public static function save()
	{
		FlxG.save.data.eotaWeeksBeatenTop = weeksBeatenTop;
		FlxG.save.data.eotaNightmareSeen = nightmareSeen;
		FlxG.save.flush();
	}

	// ---------- Recording progress (called from PlayState) ----------

	/** Call when a Story Mode week is finished (not in practice/botplay). */
	public static function onStoryWeekBeaten(week:WeekData, weekName:String, difficultyName:String)
	{
		if(week == null || weekName == null || difficultyName == null) return;
		load();
		if(difficultyName.trim().toLowerCase() == getTopDifficulty(week).toLowerCase())
		{
			weeksBeatenTop.set(weekName, true);
			save();
		}
	}

	// ---------- Queries ----------

	public static function getCategory(week:WeekData):String
	{
		if(week == null || week.category == null) return 'story';
		var cat:String = week.category.trim().toLowerCase();
		return SECTIONS.contains(cat) ? cat : 'story';
	}

	public static function getLinkedWeek(week:WeekData):String
	{
		if(week == null || week.linkedWeek == null) return '';
		return week.linkedWeek.trim();
	}

	/** "Master" if the week has it, otherwise its last (highest) difficulty. */
	public static function getTopDifficulty(week:WeekData):String
	{
		var diffs:Array<String> = getDifficultyList(week);
		for (diff in diffs)
			if(diff.toLowerCase() == TOP_DIFFICULTY.toLowerCase())
				return diff;
		return diffs[diffs.length - 1];
	}

	static function getDifficultyList(week:WeekData):Array<String>
	{
		var list:Array<String> = [];
		if(week != null && week.difficulties != null)
		{
			for (diff in week.difficulties.split(','))
			{
				var d:String = diff.trim();
				if(d.length > 0) list.push(d);
			}
		}
		if(list.length < 1) list = Difficulty.defaultList.copy();
		return list;
	}

	public static function isWeekBeaten(weekName:String):Bool
	{
		return weekName != null && weekName.length > 0 && StoryMenuState.weekCompleted.get(weekName) == true;
	}

	public static function isWeekBeatenTop(weekName:String):Bool
	{
		load();
		return weekName != null && weekName.length > 0 && weeksBeatenTop.get(weekName) == true;
	}

	public static function isSongPlayed(songName:String):Bool
	{
		return SongClears.isCleared(songName);
	}

	/** Is this week's content playable in Freeplay? (weekName = week file name) */
	public static function isWeekUnlocked(week:WeekData, weekName:String):Bool
	{
		if(week == null) return false;
		var linked:String = getLinkedWeek(week);
		var category:String = getCategory(week);

		if(category == 'bonus')
			return (linked.length > 0) ? isWeekBeaten(linked) : week.startUnlocked;

		if(category == 'nightmare')
			return linked.length > 0 && isWeekBeatenTop(linked) && allBonusSongsPlayed(linked);

		// story
		return isWeekBeaten(weekName);
	}

	/** Every Bonus song linked to a story week has been cleared in Freeplay. */
	public static function allBonusSongsPlayed(storyWeekName:String):Bool
	{
		for (name => week in WeekData.weeksLoaded)
		{
			if(getCategory(week) != 'bonus' || getLinkedWeek(week) != storyWeekName) continue;
			for (song in week.songs)
				if(!isSongPlayed(song[0]))
					return false;
		}
		return true;
	}

	/** Weeks belonging to a section, in weekList order. WeekData must be loaded for Freeplay. */
	public static function getWeeksInSection(section:String):Array<String>
	{
		var result:Array<String> = [];
		for (name in WeekData.weeksList)
		{
			var week:WeekData = WeekData.weeksLoaded.get(name);
			if(week != null && getCategory(week) == section)
				result.push(name);
		}
		return result;
	}

	/** A section opens once at least one of its weeks is unlocked. */
	public static function isSectionUnlocked(section:String):Bool
	{
		for (name in getWeeksInSection(section))
			if(isWeekUnlocked(WeekData.weeksLoaded.get(name), name))
				return true;
		return false;
	}

	/** Nightmare weeks that are unlocked but haven't been announced yet. */
	public static function getNewNightmareWeeks():Array<String>
	{
		load();
		var result:Array<String> = [];
		for (name in getWeeksInSection('nightmare'))
			if(isWeekUnlocked(WeekData.weeksLoaded.get(name), name) && nightmareSeen.get(name) != true)
				result.push(name);
		return result;
	}

	/**
	 * PRE-RELEASE TESTING: unlock (or lock) every Freeplay section and song.
	 * Marks every story week as beaten and beaten on Master, and every Bonus song as cleared.
	 * Locking can't un-clear Bonus songs (SongClears has no remove), but Story/Nightmare relock.
	 */
	public static function debugSetAll(unlock:Bool)
	{
		load();
		for (name => week in WeekData.weeksLoaded)
		{
			var cat:String = getCategory(week);
			if(cat == 'story')
			{
				if(unlock)
				{
					StoryMenuState.weekCompleted.set(name, true);
					weeksBeatenTop.set(name, true);
				}
				else
				{
					StoryMenuState.weekCompleted.remove(name);
					weeksBeatenTop.remove(name);
				}
			}
			else if(cat == 'bonus' && unlock)
			{
				for (song in week.songs) SongClears.markCleared(song[0]);
			}
		}
		if(!unlock) nightmareSeen.clear(); // so the NEW popup shows again
		FlxG.save.data.weekCompleted = StoryMenuState.weekCompleted;
		save();
	}

	public static function markNightmareSeen(names:Array<String>)
	{
		if(names == null || names.length < 1) return;
		load();
		for (name in names) nightmareSeen.set(name, true);
		save();
	}
}
