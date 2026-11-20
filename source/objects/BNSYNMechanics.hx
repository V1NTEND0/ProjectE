package objects;

import flixel.text.FlxText.FlxTextBorderStyle;
import objects.BNSYNNotes as N;

/**
 * Runtime side of the BNSYN note types. One instance lives in PlayState (PlayState.bnsyn).
 *
 * PlayState hooks into it at:
 *   - update()      -> timers, lane blocks, transparency, speed, drains, Ash countdown display
 *   - onNoteSpawn() -> keeps newly spawned notes in line with the current White/alpha state
 *   - onPlayerHit() -> starts each note type's effect (player hits only, never the opponent)
 *   - beatHit()     -> Ash Note drain
 *
 * All timers run on real seconds while the game is unpaused (PlayState.update does not tick while paused).
 */
class BNSYNMechanics
{
	var game:PlayState;
	var decBeat:Float = 0;

	// Trap / Nightmare Trap: seconds left per lane. A lane is blocked while its timer is > 0,
	// so overlapping blocks from either trap type extend each other instead of cancelling.
	var laneBlock:Array<Float> = [];
	var laneShownBlocked:Array<Bool> = [];

	// Transparency (Black / Nightmare Black / White)
	var baseAlpha:Float = 1;
	var blackStacks:Array<Float> = []; // seconds left per stack (infinite when permanent)
	var phantomTime:Float = 0;
	public var ordinaryAlpha(default, null):Float = 1;

	// White Note
	public var whiteActive(default, null):Bool = false;
	var whiteUseTexture:Bool = false;

	// Speed Note: seconds left per boost
	var speedStacks:Array<Float> = [];

	// Inferno Note: seconds left per drain
	var infernoDrains:Array<Float> = [];

	// Ash Note: the beat each stack expires on (each stack counts down on its own)
	var ashStacks:Array<Float> = [];
	var ashText:FlxText;
	var ashLastText:String = null;

	public function new(game:PlayState, chartNoteTypes:Array<String>)
	{
		this.game = game;
		var has = function(t:String) return chartNoteTypes != null && chartNoteTypes.contains(t);

		if(has(N.NIGHTMARE_BLACK) && N.currentSong() == 'phantom-score')
			baseAlpha = N.PHANTOM_BASE_ALPHA;
		else if(has(N.BLACK))
			baseAlpha = 1 - N.BLACK_START_TRANSPARENCY;
		ordinaryAlpha = baseAlpha;

		if(has(N.WHITE))
			whiteUseTexture = !PlayState.isPixelStage && Paths.fileExists('images/${N.WHITE_TEXTURE}.png', IMAGE);

		if(has(N.ASH))
		{
			ashText = new FlxText(FlxG.width - 100, FlxG.height * 0.28, 90, '', 20);
			ashText.setFormat(Paths.font('vcr.ttf'), 20, 0xFFFF8C40, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			ashText.borderSize = 1.5;
			ashText.scrollFactor.set();
			ashText.visible = false;
			ashText.cameras = [game.camHUD];
			game.uiGroup.add(ashText);
		}
	}

	// ------------------------------------------------------------------ hooks

	public function update(elapsed:Float, curDecBeat:Float):Void
	{
		decBeat = curDecBeat;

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
				game.songSpeed -= N.SPEED_BOOST;
			}
		}

		// Inferno drains, each spread evenly over INFERNO_TIME
		i = infernoDrains.length;
		while(--i >= 0)
		{
			var dt:Float = Math.min(elapsed, infernoDrains[i]);
			game.health -= (N.INFERNO_DRAIN / N.INFERNO_TIME) * dt;
			infernoDrains[i] -= dt;
			if(infernoDrains[i] <= 0) infernoDrains.splice(i, 1);
		}

		// Transparency of ordinary notes
		ordinaryAlpha = computeOrdinaryAlpha();
		for (note in game.notes.members)
			if(note != null && note.exists) applyAlpha(note);

		updateAshText();
	}

	public function onNoteSpawn(note:Note):Void
	{
		if(note == null) return;
		if(whiteActive) whiten(note);
		applyAlpha(note);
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

			case 'White Note':
				// Cancel invisibility, drop Black stacks (back to the baseline), reskin to white.
				phantomTime = 0;
				blackStacks = [];
				if(!whiteActive)
				{
					whiteActive = true;
					for (n in game.notes.members)
						if(n != null && n.exists) whiten(n);
				}

			case 'Nightmare Black Note':
				phantomTime = N.NIGHTMARE_BLACK_DURATION; // re-hitting resets the timer

			case 'Black Note':
				blackStacks.push(N.BLACK_STACK_DURATION > 0 ? N.BLACK_STACK_DURATION : Math.POSITIVE_INFINITY);

			case 'Bass Note':
				game.camGame.shake(N.BASS_SHAKE, N.BASS_SHAKE_TIME);
				game.camHUD.shake(N.BASS_SHAKE * 0.6, N.BASS_SHAKE_TIME);

			case 'Inferno Note':
				if(N.infernoInstant()) game.health -= N.INFERNO_DRAIN;
				else infernoDrains.push(N.INFERNO_TIME);

			case 'Speed Note':
				game.songSpeed += N.SPEED_BOOST;
				speedStacks.push(N.SPEED_DURATION);

			case 'Blackout Speed Note':
				game.songSpeed += N.BLACKOUT_SPEED_BOOST;

			case 'Ash Note':
				ashStacks.push(decBeat + N.ASH_STACK_BEATS);
				updateAshText();

			// 'Altered Inferno Note' needs nothing here: its boosted hitHealth is set up in BNSYNNotes.
		}

		// Apply lane blocks and transparency changes on the same frame as the hit
		syncLanes();
		ordinaryAlpha = computeOrdinaryAlpha();
	}

	public function beatHit(beat:Int):Void
	{
		if(ashStacks.length == 0) return;

		// Expire first so each stack drains exactly once per beat it is alive.
		var i:Int = ashStacks.length;
		while(--i >= 0)
			if(ashStacks[i] <= beat) ashStacks.splice(i, 1);

		if(ashStacks.length > 0)
			game.health -= N.ASH_DRAIN_PER_STACK * ashStacks.length;

		updateAshText();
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
		for (i in 0...laneBlock.length)
		{
			while(laneShownBlocked.length <= i) laneShownBlocked.push(false);
			var blocked:Bool = laneBlock[i] > 0;
			if(blocked == laneShownBlocked[i]) continue;
			laneShownBlocked[i] = blocked;

			while(game.strumsBlocked.length <= i) game.strumsBlocked.push(false);
			game.strumsBlocked[i] = blocked;

			var strum:StrumNote = game.playerStrums.members[i];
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

	// ------------------------------------------------------------------ transparency

	function computeOrdinaryAlpha():Float
	{
		if(phantomTime > 0) return 0;
		if(blackStacks.length == 0) return baseAlpha;

		// Each stack adds BLACK_STEP transparency, never past BLACK_CAP,
		// and never makes notes MORE visible than the baseline.
		var stacked:Float = baseAlpha - N.BLACK_STEP * blackStacks.length;
		return Math.min(baseAlpha, Math.max(1 - N.BLACK_CAP, stacked));
	}

	inline function applyAlpha(note:Note):Void
		note.effectAlpha = N.isOrdinary(note.noteType) ? ordinaryAlpha : 1;

	// ------------------------------------------------------------------ white reskin

	function whiten(note:Note):Void
	{
		if(note.extraData.exists('bnsynWhite')) return;
		if(!N.WHITE_RESKINS_SPECIAL_NOTES && !N.isOrdinary(note.noteType)) return;
		note.extraData.set('bnsynWhite', true);

		if(whiteUseTexture)
		{
			note.texture = N.WHITE_TEXTURE;
		}
		else if(note.rgbShader != null && note.rgbShader.enabled)
		{
			note.rgbShader.r = N.WHITE_FILL;
			note.rgbShader.g = N.WHITE_HIGHLIGHT;
			note.rgbShader.b = N.WHITE_OUTLINE;
			note.noteSplashData.r = N.WHITE_FILL;
			note.noteSplashData.g = N.WHITE_HIGHLIGHT;
			note.noteSplashData.b = N.WHITE_OUTLINE;
		}
	}

	// ------------------------------------------------------------------ Ash display

	function updateAshText():Void
	{
		if(ashText == null) return;
		if(ashStacks.length == 0)
		{
			ashText.visible = false;
			ashLastText = null;
			return;
		}

		// Header + one line per stack showing that stack's own remaining beats (soonest first).
		var str:String = 'ASH\nx${ashStacks.length}';
		var shown:Int = 0;
		for (expiry in ashStacks)
		{
			if(shown >= 8) { str += '\n...'; break; }
			str += '\n' + Std.int(Math.max(1, Math.ceil(expiry - decBeat)));
			shown++;
		}

		if(str != ashLastText)
		{
			ashText.text = str;
			ashLastText = str;
		}
		ashText.visible = true;
	}
}
