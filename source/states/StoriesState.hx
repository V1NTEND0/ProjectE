package states;

import flixel.math.FlxRect;
import flixel.text.FlxText.FlxTextBorderStyle;

typedef StoryEntry = {
	var title:String;
	var text:String;
	@:optional var image:String;      // under images/, without .png (e.g. "stories/valyn")
	@:optional var unlockWeek:String; // week FILE name (e.g. "EchoesWeek2"); entry shows "???" until it's cleared
}

/**
 * Lore reader opened from the main menu's STORIES button.
 * Content comes from data/stories.json (in your mod folder or assets/shared):
 *
 * { "entries": [
 *     { "title": "The Lighthouse Curse", "image": "stories/valyn", "text": "Long text...\n\nNew paragraph." },
 *     { "title": "Speed Attack", "unlockWeek": "EchoesWeek2", "text": "..." }
 * ] }
 *
 * Up/Down pick an entry, Left/Right or the mouse wheel scroll its text, Back returns.
 */
class StoriesState extends MusicBeatState
{
	static inline var LIST_X:Float = 40;
	static inline var LIST_TOP:Float = 110;
	static inline var LIST_W:Int = 360;
	static inline var ROW_H:Float = 48;
	static inline var PANEL_X:Float = 430;
	static inline var PANEL_Y:Float = 90;
	static inline var PANEL_W:Int = 810;
	static inline var PANEL_H:Int = 600;
	static inline var IMAGE_MAX_H:Float = 250;
	static inline var ACCENT:FlxColor = 0xFFAA00FF;

	static var curSelected:Int = 0;

	var entries:Array<StoryEntry> = [];
	var titles:FlxTypedGroup<FlxText>;
	var picture:FlxSprite;
	var body:FlxText;
	var hint:FlxText;
	var textTop:Float = 0;
	var viewH:Float = 0;
	var scroll:Float = 0;
	var maxScroll:Float = 0;

	override function create()
	{
		super.create();
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Reading the Stories", null);
		#end

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuBG'));
		var cover:Float = Math.max(FlxG.width / bg.width, FlxG.height / bg.height);
		bg.setGraphicSize(Math.ceil(bg.width * cover), Math.ceil(bg.height * cover));
		bg.updateHitbox();
		bg.screenCenter();
		bg.color = 0xFF3A3A3A;
		bg.antialiasing = ClientPrefs.data.antialiasing;
		add(bg);

		var panel:FlxSprite = new FlxSprite(PANEL_X, PANEL_Y).makeGraphic(PANEL_W, PANEL_H, 0xCC0B0614);
		add(panel);
		var edge:FlxSprite = new FlxSprite(PANEL_X, PANEL_Y).makeGraphic(4, PANEL_H, ACCENT);
		add(edge);

		var header:FlxText = new FlxText(LIST_X, 28, 0, 'STORIES', 48);
		header.setFormat(Paths.font('vcr.ttf'), 48, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		header.borderSize = 3;
		add(header);

		titles = new FlxTypedGroup<FlxText>();
		add(titles);

		picture = new FlxSprite();
		picture.visible = false;
		picture.antialiasing = ClientPrefs.data.antialiasing;
		add(picture);

		body = new FlxText(PANEL_X + 28, PANEL_Y + 24, PANEL_W - 56, '', 22);
		body.setFormat(Paths.font('vcr.ttf'), 22, FlxColor.WHITE, LEFT);
		add(body);

		hint = new FlxText(0, FlxG.height - 30, FlxG.width - 40, 'UP/DOWN: choose    LEFT/RIGHT or wheel: scroll    BACK: return', 16);
		hint.setFormat(Paths.font('vcr.ttf'), 16, 0xFFBBBBBB, RIGHT);
		add(hint);

		loadEntries();
		if(entries.length == 0)
		{
			body.text = 'No stories have been written yet.\n\nAdd data/stories.json to the mod to fill this page.';
			return;
		}

		for (i => e in entries)
		{
			var t:FlxText = new FlxText(LIST_X, LIST_TOP + ROW_H * i, LIST_W, isOpen(e) ? e.title : '???', 26);
			t.setFormat(Paths.font('vcr.ttf'), 26, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			t.borderSize = 2;
			t.ID = i;
			titles.add(t);
		}
		curSelected = Std.int(FlxMath.bound(curSelected, 0, entries.length - 1));
		select(0, false);
	}

	function loadEntries()
	{
		var raw:String = Paths.getTextFromFile('data/stories.json');
		if(raw == null) return;
		try
		{
			var data:Dynamic = haxe.Json.parse(raw);
			var list:Array<Dynamic> = data.entries;
			if(list != null)
				for (e in list)
					if(e != null && e.title != null)
						entries.push({title: e.title, text: e.text != null ? e.text : '', image: e.image, unlockWeek: e.unlockWeek});
		}
		catch(err:Dynamic)
		{
			body.text = 'data/stories.json could not be read:\n$err';
		}
	}

	function isOpen(e:StoryEntry):Bool
		return e.unlockWeek == null || e.unlockWeek.length == 0
			|| (StoryMenuState.weekCompleted.exists(e.unlockWeek) && StoryMenuState.weekCompleted.get(e.unlockWeek));

	function select(change:Int, playSound:Bool = true)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, entries.length - 1);
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'));

		for (t in titles)
		{
			var on:Bool = t.ID == curSelected;
			t.color = on ? ACCENT : FlxColor.WHITE;
			t.alpha = on ? 1 : 0.65;
			t.x = LIST_X + (on ? 16 : 0);
		}

		var e:StoryEntry = entries[curSelected];
		var open:Bool = isOpen(e);

		// Picture (optional), scaled to fit the panel width and IMAGE_MAX_H.
		picture.visible = false;
		var top:Float = PANEL_Y + 24;
		if(open && e.image != null && e.image.length > 0 && Paths.fileExists('images/${e.image}.png', IMAGE))
		{
			picture.loadGraphic(Paths.image(e.image));
			var fit:Float = Math.min((PANEL_W - 56) / picture.frameWidth, IMAGE_MAX_H / picture.frameHeight);
			picture.setGraphicSize(Std.int(picture.frameWidth * fit), Std.int(picture.frameHeight * fit));
			picture.updateHitbox();
			picture.x = PANEL_X + (PANEL_W - picture.width) / 2;
			picture.y = top;
			picture.visible = true;
			top += picture.height + 20;
		}

		body.text = open ? e.title.toUpperCase() + '\n\n' + e.text : '???\n\nClear the week this story belongs to in Story Mode to read it.';
		textTop = top;
		viewH = (PANEL_Y + PANEL_H - 20) - textTop;
		maxScroll = Math.max(0, body.height - viewH);
		scroll = 0;
		applyScroll();
	}

	function applyScroll()
	{
		scroll = FlxMath.bound(scroll, 0, maxScroll);
		body.y = textTop - scroll;
		body.clipRect = FlxRect.get(0, scroll, body.width, viewH);
	}

	var leaving:Bool = false;
	override function update(elapsed:Float)
	{
		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.8)
			FlxG.sound.music.volume = Math.min(FlxG.sound.music.volume + 0.5 * elapsed, 0.8);

		if(!leaving)
		{
			if(entries.length > 0)
			{
				if(controls.UI_UP_P) select(-1);
				if(controls.UI_DOWN_P) select(1);

				var speed:Float = 420 * elapsed;
				if(controls.UI_LEFT) { scroll -= speed; applyScroll(); }
				if(controls.UI_RIGHT) { scroll += speed; applyScroll(); }
				if(FlxG.mouse.wheel != 0) { scroll -= FlxG.mouse.wheel * 60; applyScroll(); }

				if(FlxG.mouse.justPressed)
					for (t in titles)
						if(FlxG.mouse.overlaps(t) && t.ID != curSelected)
						{
							select(t.ID - curSelected);
							break;
						}
			}

			if(controls.BACK)
			{
				leaving = true;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new MainMenuState());
			}
		}
		super.update(elapsed);
	}
}
