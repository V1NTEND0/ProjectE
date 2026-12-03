package states;

import backend.WeekData;
import backend.FreeplayUnlocks;

import openfl.utils.AssetType;

/**
 * Echoes of the Abyss - Indie Cross style Freeplay section select.
 * Pick STORY, BONUS or NIGHTMARE, then FreeplayState lists that section's songs.
 *
 * Optional art (mods/Echoes/images/freeplay/):
 *   story.png, bonus.png, nightmare.png  - panel art (any size, scaled to fit 360x480)
 *   locked.png                           - drawn over locked panels
 * Without them, coloured placeholder panels are used.
 */
class FreeplaySectionState extends MusicBeatState
{
	static var curSelected:Int = 0;

	static final PANEL_W:Int = 360;
	static final PANEL_H:Int = 480;
	static final SPACING:Int = 400;

	var labels:Array<String> = ['STORY', 'BONUS', 'NIGHTMARE'];
	var placeholderColors:Array<FlxColor> = [0xFF3A2A8C, 0xFF1F7A4D, 0xFF8C1A1A];

	var panels:Array<FlxSprite> = [];
	var lockOverlays:Array<FlxSprite> = [];
	var panelTexts:Array<FlxText> = [];
	var unlocked:Array<Bool> = [];

	var newTag:FlxText;
	var popupBG:FlxSprite;
	var popupText:FlxText;
	var popupTimer:Float = 0;

	var selectedSomething:Bool = false;
	var prerelease:Bool = false;

	override function create()
	{
		persistentUpdate = true;
		PlayState.isStoryMode = false;
		WeekData.reloadWeekFiles(false);
		Mods.loadTopMod();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("In the Menus", null);
		#end

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.color = 0xFF2B2B3A;
		bg.screenCenter();
		add(bg);

		var title:FlxText = new FlxText(0, 24, FlxG.width, 'FREEPLAY', 48);
		title.setFormat(Paths.font("vcr.ttf"), 48, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		title.borderSize = 2;
		add(title);

		for (i in 0...FreeplayUnlocks.SECTIONS.length)
		{
			var section:String = FreeplayUnlocks.SECTIONS[i];
			var isOpen:Bool = FreeplayUnlocks.isSectionUnlocked(section);
			unlocked.push(isOpen);

			var panel:FlxSprite = new FlxSprite();
			if(Paths.fileExists('images/freeplay/$section.png', IMAGE))
			{
				panel.loadGraphic(Paths.image('freeplay/$section'));
				panel.setGraphicSize(PANEL_W, PANEL_H);
				panel.updateHitbox();
			}
			else
			{
				panel.makeGraphic(PANEL_W, PANEL_H, placeholderColors[i]);
			}
			panel.antialiasing = ClientPrefs.data.antialiasing;
			panel.screenCenter(Y);
			panel.y += 20;
			add(panel);
			panels.push(panel);

			var lock:FlxSprite = new FlxSprite();
			if(Paths.fileExists('images/freeplay/locked.png', IMAGE))
			{
				lock.loadGraphic(Paths.image('freeplay/locked'));
				lock.setGraphicSize(PANEL_W, PANEL_H);
				lock.updateHitbox();
			}
			else
			{
				lock.makeGraphic(PANEL_W, PANEL_H, 0xCC000000);
			}
			lock.visible = !isOpen;
			add(lock);
			lockOverlays.push(lock);

			var txt:FlxText = new FlxText(0, 0, PANEL_W, isOpen ? labels[i] : 'LOCKED', 40);
			txt.setFormat(Paths.font("vcr.ttf"), 40, isOpen ? FlxColor.WHITE : FlxColor.GRAY, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			txt.borderSize = 2;
			add(txt);
			panelTexts.push(txt);
		}

		// "NEW!" tag + popup for freshly unlocked Nightmare songs
		var newWeeks:Array<String> = FreeplayUnlocks.getNewNightmareWeeks();
		newTag = new FlxText(0, 0, PANEL_W, 'NEW!', 32);
		newTag.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.RED, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		newTag.borderSize = 2;
		newTag.visible = newWeeks.length > 0;
		add(newTag);

		popupBG = new FlxSprite().makeGraphic(FlxG.width, 140, 0xDD000000);
		popupBG.screenCenter(Y);
		popupBG.visible = false;
		add(popupBG);

		popupText = new FlxText(0, 0, FlxG.width, '', 32);
		popupText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.RED, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		popupText.visible = false;
		add(popupText);

		if(newWeeks.length > 0)
		{
			var names:Array<String> = [];
			for (weekName in newWeeks)
			{
				var week:WeekData = WeekData.weeksLoaded.get(weekName);
				for (song in week.songs) names.push(Std.string(song[0]).toUpperCase());
			}
			popupText.text = 'NEW NIGHTMARE SONG UNLOCKED!\n' + names.join(', ');
			popupText.screenCenter(Y);
			popupBG.visible = popupText.visible = true;
			popupTimer = 3;
			FlxG.sound.play(Paths.sound('confirmMenu'));
			FreeplayUnlocks.markNightmareSeen(newWeeks);
		}

		var tip:FlxText = new FlxText(0, FlxG.height - 30, FlxG.width, 'LEFT/RIGHT to choose  -  ENTER to select  -  BACK to return', 16);
		tip.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(tip);

		// PRE-RELEASE TESTING: only active while mods/Echoes/data/prerelease.txt exists
		prerelease = Paths.fileExists('data/prerelease.txt', TEXT);
		if(prerelease)
		{
			var dev:FlxText = new FlxText(0, FlxG.height - 54, FlxG.width, 'PRERELEASE: U = unlock all  -  L = lock all', 16);
			dev.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.YELLOW, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			add(dev);
		}

		if(curSelected >= panels.length) curSelected = 0;
		changeSelection(0, false);
		snapPanels();
		super.create();
	}

	override function update(elapsed:Float)
	{
		if(FlxG.sound.music != null && FlxG.sound.music.volume < 0.7)
			FlxG.sound.music.volume += 0.5 * elapsed;

		if(popupTimer > 0)
		{
			popupTimer -= elapsed;
			if(popupTimer <= 0 || controls.ACCEPT || controls.BACK)
			{
				popupTimer = 0;
				popupBG.visible = popupText.visible = false;
			}
			super.update(elapsed);
			return;
		}

		if(prerelease && !selectedSomething && (FlxG.keys.justPressed.U || FlxG.keys.justPressed.L))
		{
			FreeplayUnlocks.debugSetAll(FlxG.keys.justPressed.U);
			FlxG.sound.play(Paths.sound('confirmMenu'));
			FlxG.resetState(); // reload the panels with the new progress
			return;
		}

		if(!selectedSomething)
		{
			if(controls.UI_LEFT_P) changeSelection(-1);
			if(controls.UI_RIGHT_P) changeSelection(1);

			if(controls.BACK)
			{
				selectedSomething = true;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new MainMenuState());
			}
			else if(controls.ACCEPT)
			{
				if(unlocked[curSelected])
				{
					selectedSomething = true;
					FlxG.sound.play(Paths.sound('confirmMenu'));
					var newSection:String = FreeplayUnlocks.SECTIONS[curSelected];
					if(FreeplayState.curCategory != newSection) FreeplayState.resetSelection();
					FreeplayState.curCategory = newSection;
					new FlxTimer().start(0.4, function(_) MusicBeatState.switchState(new FreeplayState()));
				}
				else
				{
					FlxG.sound.play(Paths.sound('cancelMenu'));
					FlxG.camera.shake(0.005, 0.2);
				}
			}
		}

		updatePanels(elapsed);
		super.update(elapsed);
	}

	function changeSelection(change:Int = 0, playSound:Bool = true)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, panels.length - 1);
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	var lerpSelected:Float = 0;
	var panelScales:Array<Float> = [];
	function snapPanels()
	{
		lerpSelected = curSelected;
		panelScales = [for (i in 0...panels.length) (i == curSelected) ? 1 : 0.85];
		updatePanels(0);
	}

	function updatePanels(elapsed:Float)
	{
		var lerpVal:Float = Math.exp(-elapsed * 9.6);
		lerpSelected = FlxMath.lerp(curSelected, lerpSelected, lerpVal);
		for (i in 0...panels.length)
		{
			var panel:FlxSprite = panels[i];
			var selected:Bool = (i == curSelected);
			panelScales[i] = FlxMath.lerp(selected ? 1 : 0.85, panelScales[i], lerpVal);

			panel.x = (FlxG.width - panel.width) / 2 + (i - lerpSelected) * SPACING;
			setScale(panel, panelScales[i]);
			panel.alpha = selected ? 1 : 0.6;

			var lock:FlxSprite = lockOverlays[i];
			lock.setPosition(panel.x, panel.y);
			setScale(lock, panelScales[i]);

			var txt:FlxText = panelTexts[i];
			txt.x = panel.x;
			txt.y = panel.y + panel.height * (0.5 + 0.5 * panelScales[i]) - 70;
			txt.alpha = panel.alpha;

			if(i == 2)
			{
				newTag.x = panel.x;
				newTag.y = panel.y + panel.height * (0.5 - 0.5 * panelScales[i]) + 12;
			}
		}
	}

	// Panels are sized to PANEL_W x PANEL_H; this applies the extra zoom on top of that.
	function setScale(spr:FlxSprite, mult:Float)
	{
		if(spr.frameWidth < 1 || spr.frameHeight < 1) return;
		spr.scale.set(PANEL_W / spr.frameWidth * mult, PANEL_H / spr.frameHeight * mult);
	}
}
