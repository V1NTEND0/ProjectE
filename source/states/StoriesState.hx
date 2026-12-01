package states;

import flixel.math.FlxRect;
import flixel.text.FlxText.FlxTextBorderStyle;

typedef StoryEntry = {
	var title:String;
	var text:String;
	@:optional var image:String;      // under images/, without .png (e.g. "stories/valyn")
	@:optional var unlockWeek:String; // week FILE name (e.g. "EchoesWeek2"): locked until that week is cleared
	@:optional var unlockSong:String; // song name (e.g. "Phantom Score"): locked until that song is finished
	@:optional var lockedHint:String; // text shown while locked
}

typedef StorySection = {
	var title:String;
	var entries:Array<StoryEntry>;
	@:optional var lockedTitle:String; // unused: a locked section is drawn as a lock icon
	@:optional var lockedHint:String;  // shown while locked
}

private typedef Row = {
	var label:String;
	var selectable:Bool;
	var heading:Bool;
	@:optional var entry:StoryEntry;
	@:optional var section:StorySection; // set on a locked-section row
}

/**
 * Lore reader opened from the main menu's STORIES button.
 * Content comes from data/stories.json (in your mod folder or assets/shared):
 *
 * {
 *   "entries": [
 *     { "title": "The Lighthouse Curse", "image": "stories/valyn", "text": "Long text..." },
 *     { "title": "Speed Attack", "unlockWeek": "EchoesWeek2", "text": "..." }
 *   ],
 *   "sections": [
 *     { "title": "NIGHTMARES", "lockedHint": "Clear a Nightmare song to open this section.",
 *       "entries": [
 *         { "title": "Phantom", "unlockSong": "Phantom Score", "text": "..." }
 *       ] }
 *   ]
 * }
 *
 * A section shows as a lock icon until at least one of its entries is unlocked; after that, each
 * entry stays "???" until its own unlockWeek / unlockSong is cleared.
 * Up/Down pick an entry, Left/Right or the mouse wheel scroll its text, Back returns.
 */
class StoriesState extends MusicBeatState
{
	static inline var LIST_X:Float = 40;
	static inline var LIST_TOP:Float = 110;
	static inline var LIST_BOTTOM:Float = 680;
	static inline var LIST_W:Int = 360;
	static inline var ROW_H:Float = 46;
	static inline var PANEL_X:Float = 430;
	static inline var PANEL_Y:Float = 90;
	static inline var PANEL_W:Int = 810;
	static inline var PANEL_H:Int = 600;
	static inline var IMAGE_MAX_H:Float = 250;
	static inline var ACCENT:FlxColor = 0xFFAA00FF;
	static inline var HEADING_COLOR:FlxColor = 0xFFFF4D6D;

	static var curSelected:Int = -1;

	var entries:Array<StoryEntry> = [];
	var sections:Array<StorySection> = [];
	var rows:Array<Row> = [];
	var labels:Array<FlxText> = [];
	var locks:Map<Int, FlxSprite> = new Map();
	var picture:FlxSprite;
	var body:FlxText;
	var textTop:Float = 0;
	var viewH:Float = 0;
	var scroll:Float = 0;
	var maxScroll:Float = 0;
	var listScroll:Float = 0;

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

		add(new FlxSprite(PANEL_X, PANEL_Y).makeGraphic(PANEL_W, PANEL_H, 0xCC0B0614));
		add(new FlxSprite(PANEL_X, PANEL_Y).makeGraphic(4, PANEL_H, ACCENT));

		picture = new FlxSprite();
		picture.visible = false;
		picture.antialiasing = ClientPrefs.data.antialiasing;
		add(picture);

		body = new FlxText(PANEL_X + 28, PANEL_Y + 24, PANEL_W - 56, '', 22);
		body.setFormat(Paths.font('vcr.ttf'), 22, FlxColor.WHITE, LEFT);
		add(body);

		loadData();
		buildRows();

		for (i => row in rows)
		{
			var t:FlxText = new FlxText(LIST_X, 0, LIST_W, row.label, row.heading ? 22 : 26);
			t.setFormat(Paths.font('vcr.ttf'), row.heading ? 22 : 26, row.heading ? HEADING_COLOR : FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			t.borderSize = 2;
			t.ID = i;
			labels.push(t);
			add(t);

			// A locked section is shown as a lock icon instead of text.
			if(row.section != null)
			{
				t.text = '';
				var lock:FlxSprite = new FlxSprite(LIST_X);
				if(Paths.fileExists('images/stories/lock.png', IMAGE))
					lock.loadGraphic(Paths.image('stories/lock'));
				else
				{
					lock.frames = Paths.getSparrowAtlas('campaign_menu_UI_assets');
					lock.animation.addByPrefix('lock', 'lock');
					lock.animation.play('lock');
				}
				lock.setGraphicSize(0, Std.int(ROW_H - 6));
				lock.updateHitbox();
				lock.antialiasing = ClientPrefs.data.antialiasing;
				locks.set(i, lock);
				add(lock);
			}
		}

		var header:FlxText = new FlxText(LIST_X, 28, 0, 'STORIES', 48);
		header.setFormat(Paths.font('vcr.ttf'), 48, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		header.borderSize = 3;
		add(header);
		var hint:FlxText = new FlxText(0, FlxG.height - 30, FlxG.width - 40, 'UP/DOWN: choose    LEFT/RIGHT or wheel: scroll    BACK: return', 16);
		hint.setFormat(Paths.font('vcr.ttf'), 16, 0xFFBBBBBB, RIGHT);
		add(hint);

		if(firstSelectable() < 0)
		{
			if(body.text.length == 0)
				body.text = 'No stories have been written yet.\n\nAdd data/stories.json to the mod to fill this page.';
			return;
		}
		if(curSelected < 0 || curSelected >= rows.length || !rows[curSelected].selectable)
			curSelected = firstSelectable();
		select(0, false);
	}

	// ------------------------------------------------------------------ data

	function loadData()
	{
		var raw:String = Paths.getTextFromFile('data/stories.json');
		if(raw == null) return;
		try
		{
			var data:Dynamic = haxe.Json.parse(raw);
			entries = readEntries(data.entries);
			var secs:Array<Dynamic> = data.sections;
			if(secs != null)
				for (s in secs)
					if(s != null)
						sections.push({
							title: s.title != null ? s.title : 'SECTION',
							entries: readEntries(s.entries),
							lockedTitle: s.lockedTitle,
							lockedHint: s.lockedHint
						});
		}
		catch(err:Dynamic)
		{
			body.text = 'data/stories.json could not be read:\n$err';
		}
	}

	function readEntries(list:Array<Dynamic>):Array<StoryEntry>
	{
		var out:Array<StoryEntry> = [];
		if(list == null) return out;
		for (e in list)
			if(e != null && e.title != null)
				out.push({title: e.title, text: e.text != null ? e.text : '', image: e.image,
					unlockWeek: e.unlockWeek, unlockSong: e.unlockSong, lockedHint: e.lockedHint});
		return out;
	}

	public static function isOpen(e:StoryEntry):Bool
	{
		if(e.unlockWeek != null && e.unlockWeek.length > 0
			&& !(StoryMenuState.weekCompleted.exists(e.unlockWeek) && StoryMenuState.weekCompleted.get(e.unlockWeek)))
			return false;
		if(e.unlockSong != null && e.unlockSong.length > 0 && !SongClears.isCleared(e.unlockSong))
			return false;
		return true;
	}

	/** A section opens as soon as any one of its entries is unlocked. */
	static function sectionOpen(s:StorySection):Bool
	{
		for (e in s.entries) if(isOpen(e)) return true;
		return false;
	}

	function buildRows()
	{
		for (e in entries)
			rows.push({label: isOpen(e) ? e.title : '???', selectable: true, heading: false, entry: e});

		for (s in sections)
		{
			if(sectionOpen(s))
			{
				rows.push({label: s.title, selectable: false, heading: true});
				for (e in s.entries)
					rows.push({label: isOpen(e) ? e.title : '???', selectable: true, heading: false, entry: e});
			}
			else
				rows.push({label: s.lockedTitle != null ? s.lockedTitle : '???', selectable: true, heading: false, section: s});
		}
	}

	function firstSelectable():Int
	{
		for (i => r in rows) if(r.selectable) return i;
		return -1;
	}

	// ------------------------------------------------------------------ selection + display

	function select(change:Int, playSound:Bool = true)
	{
		if(change != 0)
		{
			var i:Int = curSelected;
			for (_ in 0...rows.length)
			{
				i = FlxMath.wrap(i + change, 0, rows.length - 1);
				if(rows[i].selectable) break;
			}
			curSelected = i;
		}
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'));

		// Keep the selected row inside the visible part of the list.
		var rowY:Float = ROW_H * curSelected;
		var viewList:Float = LIST_BOTTOM - LIST_TOP;
		if(rowY - listScroll > viewList - ROW_H) listScroll = rowY - viewList + ROW_H;
		if(rowY - listScroll < 0) listScroll = rowY;
		if(curSelected == firstSelectable()) listScroll = 0;

		for (i => t in labels)
		{
			var on:Bool = i == curSelected;
			var r:Row = rows[i];
			t.y = LIST_TOP + ROW_H * i - listScroll;
			t.visible = t.y >= LIST_TOP - 4 && t.y + ROW_H <= LIST_BOTTOM + 8;
			if(!r.heading)
			{
				t.color = on ? ACCENT : FlxColor.WHITE;
				t.alpha = on ? 1 : 0.65;
			}
			t.x = LIST_X + (on ? 16 : 0);

			var lock:FlxSprite = locks.get(i);
			if(lock != null)
			{
				lock.x = t.x;
				lock.y = t.y;
				lock.visible = t.visible;
				lock.alpha = on ? 1 : 0.65;
				lock.color = on ? ACCENT : FlxColor.WHITE;
			}
		}

		showRow(rows[curSelected]);
	}

	function showRow(r:Row)
	{
		picture.visible = false;
		var top:Float = PANEL_Y + 24;

		if(r.section != null)
		{
			body.text = 'LOCKED\n\n' + (r.section.lockedHint != null ? r.section.lockedHint : 'Something is still hidden here. Keep playing.');
		}
		else
		{
			var e:StoryEntry = r.entry;
			if(!isOpen(e))
			{
				body.text = '???\n\n' + (e.lockedHint != null ? e.lockedHint : 'Keep playing to unlock this story.');
			}
			else
			{
				if(e.image != null && e.image.length > 0 && Paths.fileExists('images/${e.image}.png', IMAGE))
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
				body.text = e.title.toUpperCase() + '\n\n' + e.text;
			}
		}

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
			if(curSelected >= 0)
			{
				if(controls.UI_UP_P) select(-1);
				if(controls.UI_DOWN_P) select(1);

				var speed:Float = 420 * elapsed;
				if(controls.UI_LEFT) { scroll -= speed; applyScroll(); }
				if(controls.UI_RIGHT) { scroll += speed; applyScroll(); }
				if(FlxG.mouse.wheel != 0) { scroll -= FlxG.mouse.wheel * 60; applyScroll(); }

				if(FlxG.mouse.justPressed)
					for (t in labels)
						if(t.visible && rows[t.ID].selectable && t.ID != curSelected
							&& (FlxG.mouse.overlaps(t) || (locks.exists(t.ID) && FlxG.mouse.overlaps(locks.get(t.ID)))))
						{
							curSelected = t.ID;
							select(0);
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
