package objects;

import flixel.text.FlxText.FlxTextBorderStyle;
import objects.BNSYNNotes as N;

/**
 * Everything the mechanics need from whichever gameplay screen is running them.
 * PlayState (real songs) and EditorPlayState (chart editor playtest) each provide one.
 */
typedef BNSYNHost = {
	var notes:Void->FlxTypedGroup<Note>;
	var playerStrums:Void->FlxTypedGroup<StrumNote>;
	var strumsBlocked:Void->Array<Bool>;
	var getSpeed:Void->Float;
	var setSpeed:Float->Void;
	var getHealth:Void->Float;
	var setHealth:Float->Void;
	var playbackRate:Void->Float;
	var healthGain:Void->Float;
	var shake:Float->Float->Void;
	/** Fade the lanes (receptors + notes) and the HUD together. 1 = normal, 0 = invisible. */
	var setHudAlpha:Float->Void;
	var addHud:FlxSprite->Void;
}

/**
 * Runtime side of the BNSYN note types. One instance per gameplay screen.
 *
 * Hooks:
 *   - update()      every frame while the song runs
 *   - onPlayerHit() when the player hits a note (opponent hits never trigger effects)
 *
 * Second-based timers use real time and stop while paused. Ash counts in song beats.
 */
class BNSYNMechanics
{
	var host:BNSYNHost;
	var hasBlack:Bool = false;
	var hasPhantom:Bool = false;
	var started:Bool = false;

	// Trap / Nightmare Trap: seconds left per lane. A lane is blocked while its timer is > 0,
	// so overlapping blocks from either trap type extend each other instead of cancelling.
	var laneBlock:Array<Float> = [];
	var laneShownBlocked:Array<Bool> = [];

	// Lanes + HUD transparency (Black / Nightmare Black)
	var baseAlpha:Float = 1;
	var blackStacks:Array<Float> = []; // seconds left per stack (infinite when permanent)
	var phantomTime:Float = 0;
	var appliedAlpha:Float = -1;
	public var hudAlpha(default, null):Float = 1;

	// Speed Note: seconds left per boost
	var speedStacks:Array<Float> = [];

	// Inferno Note: seconds left per drain
	var infernoDrains:Array<Float> = [];

	// Ash Note (Vs Radi acid): stacks + a beat countdown, see BNSYNNotes for the rules.
	public var ashStacks(default, null):Int = 0;
	var ashCountdown:Int = 0;
	var ashText:FlxText;
	var ashLastText:String = null;

	public function new(host:BNSYNHost, chartNoteTypes:Array<String>)
	{
		this.host = host;
		var has = function(t:String) return chartNoteTypes != null && chartNoteTypes.contains(t);

		// The starting transparency is applied on the first update(), after song scripts
		// have had their onCreate, so they can change it.
		hasBlack = has(N.BLACK);
		hasPhantom = has(N.NIGHTMARE_BLACK) && N.currentSong() == 'phantom-score';

		if(has(N.ASH))
		{
			ashText = new FlxText(FlxG.width - 100, FlxG.height * 0.28, 90, '', 20);
			ashText.setFormat(Paths.font('vcr.ttf'), 20, N.ASH_TEXT_COLOR, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			ashText.borderSize = 1.5;
			ashText.scrollFactor.set();
			ashText.visible = false;
			host.addHud(ashText);
		}
	}

	// ------------------------------------------------------------------ hooks

	public function update(elapsed:Float):Void
	{
		if(!started)
		{
			started = true;
			if(hasPhantom) baseAlpha = N.PHANTOM_BASE_ALPHA;
			else if(hasBlack) baseAlpha = 1 - N.BLACK_START_TRANSPARENCY;
		}

		// Lane blocks
		for (i in 0...laneBlock.length)
			if(laneBlock[i] > 0) laneBlock[i] = Math.max(0, laneBlock[i] - elapsed);
		syncLanes();

		// Black Note stacks, each expiring on its own
		var i:Int = blackStacks.length;
		while(--i >= 0)
		{
			blackStacks[i] -= elapsed;
			if(blackStacks[i] <= 0) blackStacks.splice(i, 1);
		}

		// Nightmare Black invisibility
		if(phantomTime > 0) phantomTime = Math.max(0, phantomTime - elapsed);

		// Speed Note boosts, each expiring on its own
		i = speedStacks.length;
		while(--i >= 0)
		{
			speedStacks[i] -= elapsed;
			if(speedStacks[i] <= 0)
			{
				speedStacks.splice(i, 1);
				host.setSpeed(host.getSpeed() - N.SPEED_BOOST);
			}
		}

		// Inferno drains, each spread evenly over INFERNO_TIME
		i = infernoDrains.length;
		while(--i >= 0)
		{
			var dt:Float = Math.min(elapsed, infernoDrains[i]);
			host.setHealth(host.getHealth() - (N.INFERNO_DRAIN / N.INFERNO_TIME) * dt);
			infernoDrains[i] -= dt;
			if(infernoDrains[i] <= 0) infernoDrains.splice(i, 1);
		}

		applyHudAlpha();
	}

	public function onPlayerHit(note:Note):Void
	{
		if(note == null || note.isSustainNote || !note.mustPress) return;
		var lane:Int = note.noteData;

		switch(note.noteType)
		{
			case 'Trap Note':
				blockLane(lane, N.trapDuration());

			case 'Nightmare Trap Note':
				blockLane(lane, N.NIGHTMARE_TRAP_DURATION);
				if(lane >= 0 && lane < N.NIGHTMARE_TRAP_ADJACENT.length)
					blockLane(N.NIGHTMARE_TRAP_ADJACENT[lane], N.NIGHTMARE_TRAP_DURATION);

			case 'Nightmare Black Note':
				phantomTime = N.NIGHTMARE_BLACK_DURATION; // re-hitting resets the timer

			case 'Black Note':
				blackStacks.push(N.BLACK_STACK_DURATION > 0 ? N.BLACK_STACK_DURATION : Math.POSITIVE_INFINITY);

			case 'Bass Note':
				host.shake(N.BASS_SHAKE, N.BASS_SHAKE_TIME);

			case 'Inferno Note':
				if(N.infernoInstant()) host.setHealth(host.getHealth() - N.INFERNO_DRAIN);
				else infernoDrains.push(N.INFERNO_TIME);

			case 'Speed Note':
				host.setSpeed(host.getSpeed() + N.SPEED_BOOST);
				speedStacks.push(N.SPEED_DURATION);

			case 'Blackout Speed Note':
				host.setSpeed(host.getSpeed() + N.BLACKOUT_SPEED_BOOST);

			case 'Ash Note':
				ashStacks++;
				ashCountdown = N.ASH_BEATS_PER_STACK; // restarts, doesn't add
				if(Paths.fileExists('sounds/${N.ASH_HIT_SOUND}.${Paths.SOUND_EXT}', SOUND))
					FlxG.sound.play(Paths.sound(N.ASH_HIT_SOUND));
				updateAshText();

			case 'Altered Inferno Note':
				// The engine already gave 1x hit health; add the rest of the multiplier.
				host.setHealth(host.getHealth() + note.hitHealth * host.healthGain() * (N.alteredInfernoMult() - 1));
			// 'White Note': a normal note with a white look, nothing to do here.
		}

		// Apply lane blocks and transparency on the same frame as the hit
		syncLanes();
		applyHudAlpha();
	}

	// ------------------------------------------------------------------ lanes

	function blockLane(lane:Int, duration:Float):Void
	{
		if(lane < 0) return;
		while(laneBlock.length <= lane) laneBlock.push(0);
		laneBlock[lane] = Math.max(laneBlock[lane], duration);
	}

	function syncLanes():Void
	{
		var blockedArr:Array<Bool> = host.strumsBlocked();
		var strums:FlxTypedGroup<StrumNote> = host.playerStrums();
		for (i in 0...laneBlock.length)
		{
			while(laneShownBlocked.length <= i) laneShownBlocked.push(false);
			var blocked:Bool = laneBlock[i] > 0;
			if(blocked == laneShownBlocked[i]) continue;
			laneShownBlocked[i] = blocked;

			if(blockedArr != null)
			{
				while(blockedArr.length <= i) blockedArr.push(false);
				blockedArr[i] = blocked;
			}

			var strum:StrumNote = strums != null ? strums.members[i] : null;
			if(strum != null)
			{
				strum.color = blocked ? N.BLOCKED_STRUM_TINT : FlxColor.WHITE;
				if(blocked)
				{
					strum.playAnim('static');
					strum.resetAnim = 0;
				}
			}
		}
	}

	// ------------------------------------------------------------------ lanes + HUD transparency

	function computeHudAlpha():Float
	{
		if(phantomTime > 0) return 0;
		if(blackStacks.length == 0) return baseAlpha;

		// Each stack adds BLACK_STEP transparency, never past BLACK_CAP,
		// and never makes things MORE visible than the baseline.
		var stacked:Float = baseAlpha - N.BLACK_STEP * blackStacks.length;
		return Math.min(baseAlpha, Math.max(1 - N.BLACK_CAP, stacked));
	}

	function applyHudAlpha():Void
	{
		hudAlpha = computeHudAlpha();
		if(hudAlpha == appliedAlpha) return; // only touch it on change, so scripts can still use it
		appliedAlpha = hudAlpha;
		host.setHudAlpha(hudAlpha);
	}

	// ------------------------------------------------------------------ Ash (acid)

	/** Call once per beat (same rules as Vs Radi's beatHit acid code). */
	public function beatHit():Void
	{
		if(ashStacks <= 0) return;

		ashCountdown--;
		if(ashCountdown > 0)
		{
			var health:Float = host.getHealth();
			var newHealth:Float = health - N.ASH_DRAIN_PER_STACK * ashStacks;
			// Not lethal unless stacks exceed the limit: stop at the floor (never heals you up to it).
			if(ashStacks <= N.ASH_LETHAL_ABOVE_STACKS)
				newHealth = Math.max(newHealth, Math.min(health, N.ASH_SAFE_FLOOR));
			if(newHealth != health) host.setHealth(newHealth);
		}
		else
		{
			ashCountdown = N.ASH_BEATS_PER_STACK;
			ashStacks--;
		}
		updateAshText();
	}

	function updateAshText():Void
	{
		if(ashText == null) return;
		if(ashStacks <= 0)
		{
			ashText.visible = false;
			ashLastText = null;
			return;
		}

		var str:String = 'ASH\nx$ashStacks\n$ashCountdown';
		if(str != ashLastText)
		{
			ashText.text = str;
			ashLastText = str;
			ashText.color = ashStacks > N.ASH_LETHAL_ABOVE_STACKS ? N.ASH_LETHAL_COLOR : N.ASH_TEXT_COLOR;
		}
		ashText.visible = true;
	}
}
