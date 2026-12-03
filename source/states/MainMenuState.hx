package states;

import flixel.FlxObject;
import flixel.effects.FlxFlicker;
import flixel.util.FlxSpriteUtil;
import flixel.graphics.FlxGraphic;
import flixel.text.FlxText.FlxTextBorderStyle;
import states.editors.MasterEditorMenu;
import options.OptionsState;
import backend.WeekData;

/**
 * Echoes main menu: a fixed column of boxed buttons on the left, over a full-screen image.
 *
 * ART (all optional, put in mods/<your mod>/images/ or assets/shared/images/):
 *   menuBG.png                      full-screen background (scaled to cover 1280x720)
 *   mainmenu/echoes_<name>.png      a button as a still image, or
 *   mainmenu/echoes_<name>.png+.xml an animated button with "<name> idle" and "<name> selected"
 *                                   (and optionally "<name> locked") animations
 *   <name> is story_mode, freeplay, stories, credits or options.
 * Any button without art is drawn as a plain labelled box, so the menu always works.
 *
 * STORIES stays locked until every Story Mode week has been cleared at least once.
 */
class MainMenuState extends MusicBeatState
{
	public static var psychEngineVersion:String = '1.0.4'; // This is also used for Discord RPC
	public static var curSelected:Int = 0;
	var allowMouse:Bool = true; //Turn this off to block mouse movement in menus

	// ---------------------------------------------------------------- layout (1280x720 screen)
	static final OPTIONS:Array<String> = ['story_mode', 'freeplay', 'stories', 'credits', 'options'];
	static final LABELS:Map<String, String> = [
		'story_mode' => 'STORY MODE', 'freeplay' => 'FREEPLAY', 'stories' => 'STORIES',
		'credits' => 'CREDITS', 'options' => 'OPTIONS'
	];
	static inline var COLUMN_X:Float = 70;        // left edge of the button column
	static inline var COLUMN_TOP:Float = 30;      // top of the first button slot
	static inline var COLUMN_BOTTOM:Float = 690;  // bottom of the last button slot
	static inline var SELECTED_SCALE:Float = 1.15; // how much the selected button grows
	static inline var SELECTED_SHIFT:Float = 40;   // how far the selected button slides right
	// Fallback box (used when a button has no art)
	static inline var BOX_W:Int = 460;
	static inline var BOX_H:Int = 104;
	static inline var BOX_FILL:FlxColor = 0xFF1A0A2E;
	static inline var BOX_FILL_SELECTED:FlxColor = 0xFF4B0F8C;
	static inline var BOX_EDGE:FlxColor = 0xFFAA00FF;
	static inline var LOCKED_TINT:FlxColor = 0xFF5A5A5A;

	var menuItems:FlxTypedGroup<FlxSprite>;
	var hasArt:Array<Bool> = [];
	var hasAnims:Array<Bool> = [];
	var boxIdle:Array<FlxGraphic> = [];
	var boxSelected:Array<FlxGraphic> = [];
	var tweens:Array<FlxTween> = [];
	var baseY:Array<Float> = [];
	var storiesUnlocked:Bool = false;

	static var showOutdatedWarning:Bool = true;
	override function create()
	{
		super.create();

		#if MODS_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("In the Menus", null);
		#end

		persistentUpdate = persistentDraw = true;
		storiesUnlocked = allWeeksCleared();

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuBG'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		var cover:Float = Math.max(FlxG.width / bg.width, FlxG.height / bg.height);
		bg.setGraphicSize(Math.ceil(bg.width * cover), Math.ceil(bg.height * cover));
		bg.updateHitbox();
		bg.screenCenter();
		bg.scrollFactor.set();
		add(bg);

		menuItems = new FlxTypedGroup<FlxSprite>();
		add(menuItems);

		var slot:Float = (COLUMN_BOTTOM - COLUMN_TOP) / OPTIONS.length;
		for (i => option in OPTIONS)
		{
			var item:FlxSprite = createMenuItem(i, option);
			item.x = COLUMN_X;
			item.y = COLUMN_TOP + slot * i + (slot - item.height) / 2;
			baseY.push(item.y);
		}

		curSelected = Std.int(FlxMath.bound(curSelected, 0, OPTIONS.length - 1));
		changeItem(0, false);

		#if ACHIEVEMENTS_ALLOWED
		// Unlocks "Freaky on a Friday Night" achievement if it's a Friday and between 18:00 PM and 23:59 PM
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
		#end

		#if CHECK_FOR_UPDATES
		if (showOutdatedWarning && ClientPrefs.data.checkForUpdates && substates.OutdatedSubState.updateVersion != psychEngineVersion) {
			persistentUpdate = false;
			showOutdatedWarning = false;
			openSubState(new substates.OutdatedSubState());
		}
		#end
	}

	/** True once every week shown in Story Mode has been cleared at least once. */
	public static function allWeeksCleared():Bool
	{
		WeekData.reloadWeekFiles(true);
		if(WeekData.weeksList.length < 1) return false;
		for (week in WeekData.weeksList)
			if(!StoryMenuState.weekCompleted.exists(week) || !StoryMenuState.weekCompleted.get(week))
				return false;
		return true;
	}

	function isLocked(i:Int):Bool
		return OPTIONS[i] == 'stories' && !storiesUnlocked;

	function createMenuItem(i:Int, name:String):FlxSprite
	{
		var item:FlxSprite = new FlxSprite();
		var key:String = 'mainmenu/echoes_$name';
		var animated:Bool = Paths.fileExists('images/$key.xml', TEXT);
		var still:Bool = !animated && Paths.fileExists('images/$key.png', IMAGE);

		if(animated)
		{
			item.frames = Paths.getSparrowAtlas(key);
			item.animation.addByPrefix('idle', '$name idle', 24, true);
			item.animation.addByPrefix('selected', '$name selected', 24, true);
			item.animation.addByPrefix('locked', '$name locked', 24, true);
			item.animation.play('idle');
		}
		else if(still)
		{
			item.loadGraphic(Paths.image(key));
		}
		else
		{
			boxIdle[i] = makeBox(name, false, isLocked(i));
			boxSelected[i] = makeBox(name, true, isLocked(i));
			item.loadGraphic(boxIdle[i]);
		}
		hasArt[i] = animated || still;
		hasAnims[i] = animated;

		if(hasArt[i] && isLocked(i) && !(animated && item.animation.exists('locked')))
			item.color = LOCKED_TINT;

		item.updateHitbox();
		item.antialiasing = ClientPrefs.data.antialiasing;
		item.scrollFactor.set();
		menuItems.add(item);
		return item;
	}

	/** Plain labelled box used for any button that has no art yet. */
	function makeBox(name:String, selected:Bool, locked:Bool):FlxGraphic
	{
		var box:FlxSprite = new FlxSprite().makeGraphic(BOX_W, BOX_H, FlxColor.TRANSPARENT, true);
		var fill:FlxColor = selected ? BOX_FILL_SELECTED : BOX_FILL;
		if(locked) fill = 0xFF202020;
		FlxSpriteUtil.drawRect(box, 0, 0, BOX_W, BOX_H, fill, {thickness: 6, color: locked ? LOCKED_TINT : BOX_EDGE});

		var label:FlxText = new FlxText(0, 0, BOX_W, LABELS.get(name), 48);
		label.setFormat(Paths.font('vcr.ttf'), 48, locked ? 0xFF8A8A8A : FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		label.borderSize = 3;
		box.stamp(label, 0, Std.int((BOX_H - label.height) / 2) - (locked ? 10 : 0));

		if(locked)
		{
			var hint:FlxText = new FlxText(0, 0, BOX_W, 'Clear every week to unlock', 18);
			hint.setFormat(Paths.font('vcr.ttf'), 18, 0xFFBBBBBB, CENTER);
			box.stamp(hint, 0, BOX_H - 30);
			label.destroy();
			hint.destroy();
		}
		else label.destroy();

		var graphic:FlxGraphic = FlxGraphic.fromBitmapData(box.pixels.clone(), false, null, false);
		graphic.persist = true;
		box.destroy();
		return graphic;
	}

	var selectedSomethin:Bool = false;
	var timeNotMoving:Float = 0;
	override function update(elapsed:Float)
	{
		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.8)
			FlxG.sound.music.volume = Math.min(FlxG.sound.music.volume + 0.5 * elapsed, 0.8);

		if (!selectedSomethin)
		{
			if (controls.UI_UP_P) changeItem(-1);
			if (controls.UI_DOWN_P) changeItem(1);

			var mouseOnItem:Bool = false;
			if (allowMouse && ((FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0) || FlxG.mouse.justPressed))
			{
				FlxG.mouse.visible = true;
				timeNotMoving = 0;
				for (i in 0...menuItems.members.length)
				{
					if(FlxG.mouse.overlaps(menuItems.members[i]))
					{
						mouseOnItem = true;
						if(i != curSelected)
						{
							curSelected = i;
							changeItem();
						}
						break;
					}
				}
			}
			else
			{
				timeNotMoving += elapsed;
				if(timeNotMoving > 2) FlxG.mouse.visible = false;
			}

			if (controls.BACK)
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new TitleState());
			}

			if (controls.ACCEPT || (FlxG.mouse.justPressed && mouseOnItem))
				selectOption();

			#if desktop
			if (controls.justPressed('debug_1'))
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				MusicBeatState.switchState(new MasterEditorMenu());
			}
			#end
		}

		super.update(elapsed);
	}

	function selectOption()
	{
		var item:FlxSprite = menuItems.members[curSelected];
		var option:String = OPTIONS[curSelected];

		if(isLocked(curSelected))
		{
			// Locked: refuse with a little shake.
			FlxG.sound.play(Paths.sound('cancelMenu'));
			if(tweens[curSelected] != null) tweens[curSelected].cancel();
			item.x = COLUMN_X + SELECTED_SHIFT + 18;
			tweens[curSelected] = FlxTween.tween(item, {x: COLUMN_X + SELECTED_SHIFT}, 0.35, {ease: FlxEase.elasticOut});
			return;
		}

		FlxG.sound.play(Paths.sound('confirmMenu'));
		selectedSomethin = true;
		FlxG.mouse.visible = false;

		for (memb in menuItems)
			if(memb != item)
				FlxTween.tween(memb, {alpha: 0}, 0.4, {ease: FlxEase.quadOut});

		FlxFlicker.flicker(item, 1, 0.06, false, false, function(flick:FlxFlicker)
		{
			switch (option)
			{
				case 'story_mode':
					MusicBeatState.switchState(new StoryMenuState());
				case 'freeplay':
					MusicBeatState.switchState(new FreeplaySectionState()); // Echoes: Story / Bonus / Nightmare select
				case 'stories':
					MusicBeatState.switchState(new StoriesState());
				case 'credits':
					MusicBeatState.switchState(new CreditsState());
				case 'options':
					MusicBeatState.switchState(new OptionsState());
					OptionsState.onPlayState = false;
					if (PlayState.SONG != null)
					{
						PlayState.SONG.arrowSkin = null;
						PlayState.SONG.splashSkin = null;
						PlayState.stageUI = 'normal';
					}
				default:
					selectedSomethin = false;
					item.visible = true;
			}
		});
	}

	function changeItem(change:Int = 0, playSound:Bool = true)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, OPTIONS.length - 1);
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'));

		for (i => item in menuItems.members)
		{
			var selected:Bool = (i == curSelected);

			if(hasAnims[i])
			{
				var anim:String = (isLocked(i) && item.animation.exists('locked')) ? 'locked' : (selected ? 'selected' : 'idle');
				item.animation.play(anim);
			}
			else if(!hasArt[i])
			{
				item.loadGraphic(selected ? boxSelected[i] : boxIdle[i]);
			}

			// Grow + slide out from the left edge for the selected one, back for the rest.
			var s:Float = selected ? SELECTED_SCALE : 1;
			if(tweens[i] != null) tweens[i].cancel();
			item.origin.set(0, item.frameHeight / 2);
			tweens[i] = FlxTween.tween(item, {"scale.x": s, "scale.y": s, x: COLUMN_X + (selected ? SELECTED_SHIFT : 0)}, 0.18, {ease: FlxEase.quadOut});
		}
	}

	override function destroy()
	{
		for (g in boxIdle) if(g != null) { g.persist = false; g.destroy(); }
		for (g in boxSelected) if(g != null) { g.persist = false; g.destroy(); }
		super.destroy();
	}
}
