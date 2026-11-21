package objects;

/**
 * BNSYN hardcoded note types (Psych Engine 1.0.4).
 *
 * This file only handles per-note SETUP (gameplay flags + colours), applied the moment a note
 * gets its type in Note.set_noteType. All runtime behaviour (timers, stacks, lane blocking,
 * transparency, speed, drains) lives in objects/BNSYNMechanics.hx.
 *
 * Every tuning number for every note type is in the CONFIG block below.
 */
class BNSYNNotes
{
	// ---------------------------------------------------------------- note type names
	public static inline var TRAP:String            = 'Trap Note';
	public static inline var NIGHTMARE_TRAP:String  = 'Nightmare Trap Note';
	public static inline var WHITE:String           = 'White Note';
	public static inline var ALTERED_INFERNO:String = 'Altered Inferno Note';
	public static inline var NIGHTMARE_BLACK:String = 'Nightmare Black Note';
	public static inline var BASS:String            = 'Bass Note';
	public static inline var INFERNO:String         = 'Inferno Note';
	public static inline var SPEED:String           = 'Speed Note';
	public static inline var BLACKOUT_SPEED:String  = 'Blackout Speed Note';
	public static inline var ASH:String             = 'Ash Note';
	public static inline var BLACK:String           = 'Black Note';

	/** Order shown in the Chart Editor's note type dropdown. */
	public static final ALL:Array<String> = [
		TRAP, NIGHTMARE_TRAP, WHITE, ALTERED_INFERNO, NIGHTMARE_BLACK,
		BASS, INFERNO, SPEED, BLACKOUT_SPEED, ASH, BLACK
	];

	// ---------------------------------------------------------------- CONFIG
	// Trap Note: blocks its own lane for this many seconds (Countermelody 3, Last Refrain 1.5: see resetConfig()).
	public static var TRAP_DURATION:Float = 5;
	// Nightmare Trap: blocks the struck lane + one adjacent lane.
	public static var NIGHTMARE_TRAP_DURATION:Float = 2;
	// Adjacent lane per direction: left->down, down->up, up->right, right->up.
	public static final NIGHTMARE_TRAP_ADJACENT:Array<Int> = [1, 2, 3, 2];
	// Tint applied to a receptor while its lane is blocked.
	public static var BLOCKED_STRUM_TINT:FlxColor = 0xFF703030;

	// Black Note: ordinary notes start this transparent once the chart contains a Black Note...
	public static var BLACK_START_TRANSPARENCY:Float = 0.50;
	// ...each hit adds this much transparency...
	public static var BLACK_STEP:Float = 0.025;
	// ...up to this cap.
	public static var BLACK_CAP:Float = 0.75;
	// Each Black Note stack lasts this many seconds, independently. 0 = permanent.
	public static var BLACK_STACK_DURATION:Float = 5;

	// Nightmare Black Note: ordinary notes invisible for this long; another hit resets the timer.
	public static var NIGHTMARE_BLACK_DURATION:Float = 1;
	// Ordinary-note base opacity in Phantom Score (when the chart has Nightmare Black Notes).
	public static var PHANTOM_BASE_ALPHA:Float = 0.10;

	// White Note: plays exactly like a normal note (normal hit health, normal miss penalty);
	// only its look differs. Art: images/noteSkins/BNSYN/White_Note.png + .xml, else recoloured white.

	// Altered Inferno: heal = normal hit health x this (Termination 7: see resetConfig()).
	public static var ALTERED_INFERNO_MULT:Float = 5;

	// Inferno: total drain (Psych max health is 2.0, so 0.5 = 25%) spread over INFERNO_TIME seconds,
	// or all at once when INFERNO_INSTANT is true.
	public static var INFERNO_DRAIN:Float = 0.5;
	public static var INFERNO_TIME:Float = 6;
	public static var INFERNO_INSTANT:Bool = false;

	// Speed Note: temporary scroll speed boost per hit (stands in for +50 BPM), stacks.
	public static var SPEED_BOOST:Float = 0.5;
	public static var SPEED_DURATION:Float = 5;
	// Blackout Speed Note: permanent boost per hit.
	public static var BLACKOUT_SPEED_BOOST:Float = 0.5;

	// Ash Note, matching Vs Radi's acid notes:
	//   hit        -> +1 stack, countdown restarts at ASH_BEATS_PER_STACK
	//   every beat -> countdown -1; while it's above 0, health -= ASH_DRAIN_PER_STACK x stacks
	//   countdown hits 0 -> one stack wears off, countdown restarts
	public static var ASH_BEATS_PER_STACK:Int = 10;
	// Health per stack per beat (Radi uses 0.005 = 0.25% of Psych's 2.0 max health).
	public static var ASH_DRAIN_PER_STACK:Float = 0.005;
	// Sound played on hit if it exists: sounds/Ash_Note.ogg
	public static var ASH_HIT_SOUND:String = 'Ash_Note';
	// The drain can only kill once stacks EXCEED this; otherwise health stops at ASH_SAFE_FLOOR.
	public static var ASH_LETHAL_ABOVE_STACKS:Int = 3;
	public static var ASH_SAFE_FLOOR:Float = 0.02;
	public static var ASH_TEXT_COLOR:FlxColor = 0xFFFF8C40;
	public static var ASH_LETHAL_COLOR:FlxColor = 0xFFFF3030;

	// Bass Note: camera shake intensity / duration.
	public static var BASS_SHAKE:Float = 0.045;
	public static var BASS_SHAKE_TIME:Float = 0.35;

	// ---------------------------------------------------------------- per-song values
	public static function currentSong():String
		return PlayState.SONG != null ? Paths.formatToSongPath(PlayState.SONG.song) : '';

	public static function trapDuration():Float return TRAP_DURATION;
	public static function alteredInfernoMult():Float return ALTERED_INFERNO_MULT;
	public static function infernoInstant():Bool return INFERNO_INSTANT;

	// ---------------------------------------------------------------- reset per song
	// Every value above can be changed by a song script, e.g. data/<song>/script.lua:
	//   setPropertyFromClass('objects.BNSYNNotes', 'BLACK_STEP', 0.04)
	// (use difficultyName to vary it per difficulty). resetConfig() runs at the start of every
	// song, before any script, so a change never leaks into the next song.
	static var _defaults:Map<String, Dynamic> = null;

	static final CONFIG_FIELDS:Array<String> = [
		'TRAP_DURATION', 'NIGHTMARE_TRAP_DURATION', 'BLOCKED_STRUM_TINT',
		'BLACK_START_TRANSPARENCY', 'BLACK_STEP', 'BLACK_CAP', 'BLACK_STACK_DURATION',
		'NIGHTMARE_BLACK_DURATION', 'PHANTOM_BASE_ALPHA', 'ALTERED_INFERNO_MULT',
		'INFERNO_DRAIN', 'INFERNO_TIME', 'INFERNO_INSTANT',
		'SPEED_BOOST', 'SPEED_DURATION', 'BLACKOUT_SPEED_BOOST',
		'ASH_BEATS_PER_STACK', 'ASH_DRAIN_PER_STACK', 'ASH_HIT_SOUND', 'ASH_LETHAL_ABOVE_STACKS',
		'ASH_SAFE_FLOOR', 'ASH_TEXT_COLOR', 'ASH_LETHAL_COLOR', 'BASS_SHAKE', 'BASS_SHAKE_TIME'
	];

	public static function resetConfig():Void
	{
		if(_defaults == null)
		{
			// First call: remember the values written in this file.
			_defaults = new Map();
			for (f in CONFIG_FIELDS) _defaults.set(f, Reflect.field(BNSYNNotes, f));
		}
		else
		{
			for (f in CONFIG_FIELDS) Reflect.setField(BNSYNNotes, f, _defaults.get(f));
		}

		// Per-song starting values (a song script can still change these).
		switch(currentSong())
		{
			case 'countermelody': TRAP_DURATION = 3;
			case 'last-refrain': TRAP_DURATION = 1.5;
			case 'termination': ALTERED_INFERNO_MULT = 7;
			case 'pyroclasm': INFERNO_INSTANT = true;
		}
	}

	// ---------------------------------------------------------------- helpers
	public static function isSpecial(type:String):Bool
		return type != null && ALL.contains(type);

	/** Notes the player should avoid: botplay skips them and they sort behind normal notes. */
	static function isHarmful(type:String):Bool
		return type != ALTERED_INFERNO;

	// ---------------------------------------------------------------- per-note setup
	static var _textureChecks:Map<String, Bool> = new Map();

	/** Called from Note.set_noteType. No-op for non-BNSYN types. */
	public static function setupNote(note:Note, type:String):Void
	{
		if(!isSpecial(type)) return;

		// White Note is a normal note in every way except its colours.
		if(type == WHITE)
		{
			applyLook(note, type);
			return;
		}

		// Missing any BNSYN note is always health-neutral, never counts as a miss.
		note.missHealth = 0;
		note.missNeutral = true;

		if(isHarmful(type))
		{
			// Same pattern as Hurt Note: the player side is never auto-missed / botplay-hit,
			// the opponent side still "sings" them normally.
			note.ignoreNote = note.mustPress;
			note.lowPriority = true;
		}

		switch(type)
		{
			case 'Speed Note', 'Bass Note':
				note.hitHealth = 0; // health-neutral on hit too
		}

		applyLook(note, type);
	}

	static function applyLook(note:Note, type:String):Void
	{
		// Optional custom art: images/noteSkins/BNSYN/<Type_Name>.png + .xml (e.g. Trap_Note.png).
		if(!PlayState.isPixelStage)
		{
			var tex:String = 'noteSkins/BNSYN/' + type.replace(' ', '_');
			if(!_textureChecks.exists(tex))
				_textureChecks.set(tex, Paths.fileExists('images/$tex.png', IMAGE));
			if(_textureChecks.get(tex) == true)
			{
				note.texture = tex;
				return;
			}
		}

		// Fallback: distinct colours through the RGB shader (fill, highlight, outline).
		var c:Array<Int> = switch(type) {
			case 'Trap Note':            [0xFFE07B00, 0xFFFFE0A0, 0xFF5A2A00];
			case 'Nightmare Trap Note':  [0xFF8B0000, 0xFFFF7070, 0xFF2A0000];
			case 'White Note':           [0xFFFFFFFF, 0xFFFFFFFF, 0xFF8A8A8A];
			case 'Altered Inferno Note': [0xFF33DD55, 0xFFFFD000, 0xFF0B4D1A];
			case 'Nightmare Black Note': [0xFF101010, 0xFF9B30FF, 0xFF000000];
			case 'Bass Note':            [0xFF7B2CBF, 0xFFE0AAFF, 0xFF240046];
			case 'Inferno Note':         [0xFFFF4500, 0xFFFFD000, 0xFF6B0000];
			case 'Speed Note':           [0xFF00E5FF, 0xFFFFFFFF, 0xFF005F73];
			case 'Blackout Speed Note':  [0xFF1A2A6C, 0xFF00E5FF, 0xFF000000];
			case 'Ash Note':             [0xFF7A6A5A, 0xFFFF8C40, 0xFF2B2420];
			case 'Black Note':           [0xFF202020, 0xFF808080, 0xFF000000];
			default: null;
		}
		if(c == null || note.rgbShader == null) return;

		note.rgbShader.r = c[0];
		note.rgbShader.g = c[1];
		note.rgbShader.b = c[2];
		note.noteSplashData.r = c[0];
		note.noteSplashData.g = c[1];
		note.noteSplashData.b = c[2];
	}

	public static function clearCache():Void
		_textureChecks.clear();
}
