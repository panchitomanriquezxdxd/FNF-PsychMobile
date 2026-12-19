package backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.math.FlxMath;
import flixel.sound.FlxSound;
import flixel.util.FlxColor;
import objects.Character;
import states.PlayState;

/**
 * API de scripting de FNF V-Slice 0.8.7 expuesta a los scripts HScript (Iris) de Psych Engine.
 *
 * Se registra con `VSliceAPI.register` desde `HScript.preset()`. Las clases cuyo nombre choca con Psych
 * (`Conductor`, `PlayState`) se exponen como `VSConductor` / `VSPlayState`; los scripts convertidos desde
 * `.hxc` (ver `VSliceScript`) las usan automaticamente. El resto (`FunkinSprite`, `FunkinSound`,
 * `Preferences`, `Constants`, `MathUtil`) se registra con su nombre original de V-Slice.
 *
 * Es una implementacion parcial y "best effort": cubre lo que usan la mayoria de mods, no toda la API.
 */
@:keep
class VSliceAPI
{
	public static function register(set:String->Dynamic->Void):Void
	{
		set('FunkinSprite', VSFunkinSprite);
		set('FunkinSound', VSFunkinSound);
		set('Preferences', VSPreferences);
		set('Constants', VSConstants);
		set('MathUtil', VSMathUtil);
		set('VSConductor', VSConductor);
		set('VSPlayState', VSPlayState);
		set('VSEvents', VSEvents);
	}
}

// ------------------------------------------------------------------ Conductor
@:keep
class VSConductor
{
	public static var instance(get, never):VSConductor;
	static var _instance:VSConductor;

	static function get_instance():VSConductor
	{
		if (_instance == null) _instance = new VSConductor();
		return _instance;
	}

	public function new() {}

	public var songPosition(get, never):Float;
	public var bpm(get, never):Float;
	public var startingBPM(get, never):Float;
	public var beatLengthMs(get, never):Float;
	public var stepLengthMs(get, never):Float;
	public var measureLengthMs(get, never):Float;
	public var timeSignatureNumerator(get, never):Int;
	public var timeSignatureDenominator(get, never):Int;
	public var beatsPerMeasure(get, never):Float;
	public var stepsPerMeasure(get, never):Int;
	public var currentBeat(get, never):Int;
	public var currentStep(get, never):Int;
	public var currentMeasure(get, never):Int;
	public var currentBeatTime(get, never):Float;
	public var currentStepTime(get, never):Float;
	public var currentMeasureTime(get, never):Float;
	public var globalOffset(get, never):Int;
	public var combinedOffset(get, never):Float;

	function get_songPosition():Float return Conductor.songPosition;
	function get_bpm():Float return Conductor.bpm;
	function get_startingBPM():Float return (PlayState.SONG != null) ? PlayState.SONG.bpm : Conductor.bpm;
	function get_beatLengthMs():Float return Conductor.crochet;
	function get_stepLengthMs():Float return Conductor.stepCrochet;
	function get_measureLengthMs():Float return Conductor.crochet * 4;
	function get_timeSignatureNumerator():Int return 4;
	function get_timeSignatureDenominator():Int return 4;
	function get_beatsPerMeasure():Float return 4;
	function get_stepsPerMeasure():Int return 16;
	function get_currentBeat():Int return (PlayState.instance != null) ? Std.int(Reflect.getProperty(PlayState.instance, 'curBeat')) : 0;
	function get_currentStep():Int return (PlayState.instance != null) ? Std.int(Reflect.getProperty(PlayState.instance, 'curStep')) : 0;
	function get_currentMeasure():Int return Std.int(get_currentBeat() / 4);
	function get_currentBeatTime():Float return Conductor.songPosition / Conductor.crochet;
	function get_currentStepTime():Float return Conductor.songPosition / Conductor.stepCrochet;
	function get_currentMeasureTime():Float return Conductor.songPosition / (Conductor.crochet * 4);
	function get_globalOffset():Int return ClientPrefs.data.noteOffset;
	function get_combinedOffset():Float return ClientPrefs.data.noteOffset;

	public function getTimeInSteps(ms:Float):Float return ms / Conductor.stepCrochet;
	public function getStepTimeInMs(stepTime:Float):Float return stepTime * Conductor.stepCrochet;
	public function getBeatTimeInMs(beatTime:Float):Float return beatTime * Conductor.crochet;
	public function getTimeInMeasures(ms:Float):Float return ms / (Conductor.crochet * 4);
	public function getMeasureTimeInMs(measureTime:Float):Float return measureTime * Conductor.crochet * 4;
}

// ------------------------------------------------------------------ PlayState
@:keep
class VSPlayState
{
	public static var instance(get, never):VSPlayStateProxy;
	static var _proxy:VSPlayStateProxy;

	static function get_instance():VSPlayStateProxy
	{
		var game:PlayState = PlayState.instance;
		if (game == null) return null;
		if (_proxy == null || _proxy.game != game) _proxy = new VSPlayStateProxy(game);
		return _proxy;
	}
}

@:keep
class VSPlayStateProxy
{
	public var game(default, null):PlayState;
	public var currentStage(default, null):VSStage;

	public function new(game:PlayState)
	{
		this.game = game;
		currentStage = new VSStage(game);
	}

	public var health(get, set):Float;
	public var songScore(get, set):Float;
	public var camGame(get, never):flixel.FlxCamera;
	public var camHUD(get, never):flixel.FlxCamera;
	public var camCutscene(get, never):flixel.FlxCamera;
	public var cameraFollowPoint(get, never):flixel.FlxObject;
	public var currentCameraZoom(get, set):Float;
	public var stageZoom(get, never):Float;
	public var cameraBopMultiplier(get, set):Float;
	public var currentStageId(get, never):String;
	public var currentDifficulty(get, never):String;
	public var isMinimalMode(get, never):Bool;
	public var isInCutscene(get, set):Bool;
	public var isBotPlayMode(get, never):Bool;
	public var isPracticeMode(get, never):Bool;
	public var playbackRate(get, never):Float;
	public var vocals(get, never):FlxSound;
	public var iconP1(get, never):Dynamic;
	public var iconP2(get, never):Dynamic;
	public var playerStrumline(get, never):VSStrumline;
	public var opponentStrumline(get, never):VSStrumline;

	public var cameraBopIntensity:Float = 1.015;
	public var hudCameraZoomIntensity:Float = 0.03;
	public var cameraZoomRate:Int = 4;
	public var cameraZoomRateOffset:Int = 0;

	function get_health():Float return game.health;
	function set_health(v:Float):Float return game.health = v;
	function get_songScore():Float return game.songScore;
	function set_songScore(v:Float):Float return game.songScore = Std.int(v);
	function get_camGame() return game.camGame;
	function get_camHUD() return game.camHUD;
	function get_camCutscene() return game.camOther;
	function get_cameraFollowPoint() return game.camFollow;
	function get_currentCameraZoom():Float return game.defaultCamZoom;
	function set_currentCameraZoom(v:Float):Float return game.defaultCamZoom = v;
	function get_stageZoom():Float return game.defaultCamZoom;
	function get_cameraBopMultiplier():Float return game.camZoomingMult;
	function set_cameraBopMultiplier(v:Float):Float return game.camZoomingMult = v;
	function get_currentStageId():String return PlayState.curStage;
	function get_currentDifficulty():String return Difficulty.getString().toLowerCase();
	function get_isMinimalMode():Bool return ClientPrefs.data.lowQuality;
	function get_isInCutscene():Bool return game.inCutscene;
	function set_isInCutscene(v:Bool):Bool return game.inCutscene = v;
	function get_isBotPlayMode():Bool return game.cpuControlled;
	function get_isPracticeMode():Bool return game.practiceMode;
	function get_playbackRate():Float return game.playbackRate;
	function get_vocals():FlxSound return game.vocals;
	function get_iconP1():Dynamic return game.iconP1;
	function get_iconP2():Dynamic return game.iconP2;
	function get_playerStrumline():VSStrumline return new VSStrumline(game.playerStrums);
	function get_opponentStrumline():VSStrumline return new VSStrumline(game.opponentStrums);

	public function endSong(?rightGoddamnNow:Bool):Void game.endSong();
}

@:keep
class VSStrumline
{
	public var strumlineNotes:Dynamic;

	public function new(group:Dynamic) strumlineNotes = group;

	public function getByIndex(index:Int):Dynamic return strumlineNotes.members[index];
	public function getByDirection(direction:Int):Dynamic return strumlineNotes.members[direction];
}

/** Equivalente de `funkin.play.stage.Stage` para los scripts convertidos. */
@:keep
class VSStage
{
	var game:PlayState;

	public function new(game:PlayState) this.game = game;

	public var stageId(get, never):String;
	public var stageName(get, never):String;
	public var camZoom(get, never):Float;

	function get_stageId():String return PlayState.curStage;
	function get_stageName():String return PlayState.curStage;
	function get_camZoom():Float return game.defaultCamZoom;

	public function getBoyfriend(?pop:Bool):Character return game.boyfriend;
	public function getPlayer(?pop:Bool):Character return game.boyfriend;
	public function getDad(?pop:Bool):Character return game.dad;
	public function getOpponent(?pop:Bool):Character return game.dad;
	public function getGirlfriend(?pop:Bool):Character return game.gf;

	public function getCharacter(id:String):Character
	{
		for (c in [game.boyfriend, game.dad, game.gf])
			if (c != null && c.curCharacter == id) return c;
		return null;
	}

	public function getNamedProp(name:String):Dynamic return MusicBeatState.getVariables().get(name);

	public function addProp(prop:Dynamic, ?name:String):Void
	{
		game.add(prop);
		if (name != null) MusicBeatState.getVariables().set(name, prop);
	}

	public function addBopper(bopper:Dynamic, ?name:String):Void addProp(bopper, name);

	public function refresh():Void {}
	public function resetStage():Void {}
	public function pause():Void {}
	public function resume():Void {}
}

// ------------------------------------------------------------------ FunkinSprite
@:keep
class VSFunkinSprite extends FlxSprite
{
	public static function create(x:Float = 0.0, y:Float = 0.0, key:String):VSFunkinSprite
	{
		var spr:VSFunkinSprite = new VSFunkinSprite(x, y);
		return spr.loadTexture(key);
	}

	public static function createSparrow(x:Float = 0.0, y:Float = 0.0, key:String):VSFunkinSprite
	{
		var spr:VSFunkinSprite = new VSFunkinSprite(x, y);
		return spr.loadSparrow(key);
	}

	public static function createPacker(x:Float = 0.0, y:Float = 0.0, key:String):VSFunkinSprite
	{
		var spr:VSFunkinSprite = new VSFunkinSprite(x, y);
		return spr.loadPacker(key);
	}

	/** Los atlas de Adobe Animate no se soportan: se intenta cargar como Sparrow. */
	public static function createTextureAtlas(x:Float = 0.0, y:Float = 0.0, key:String, ?assetLibrary:String, ?settings:Dynamic):VSFunkinSprite
	{
		return createSparrow(x, y, key);
	}

	public function new(?x:Float = 0, ?y:Float = 0, ?path:String)
	{
		super(x, y);
		if (path != null) loadTexture(path);
		antialiasing = ClientPrefs.data.antialiasing;
	}

	public function loadTexture(key:String):VSFunkinSprite
	{
		loadGraphic(Paths.image(key));
		return this;
	}

	public function loadSparrow(key:String):VSFunkinSprite
	{
		frames = Paths.getSparrowAtlas(key);
		return this;
	}

	public function loadPacker(key:String):VSFunkinSprite
	{
		frames = Paths.getPackerAtlas(key);
		return this;
	}

	public function makeSolidColor(width:Int, height:Int, color:FlxColor = FlxColor.WHITE):VSFunkinSprite
	{
		makeGraphic(width, height, color);
		return this;
	}

	public function hasAnimation(id:String):Bool return animation.exists(id);
	public function isAnimationDynamic(id:String):Bool return false;
	public function getCurrentAnimation():String return (animation.curAnim != null) ? animation.curAnim.name : '';
	public function isAnimationFinished():Bool return animation.curAnim == null || animation.curAnim.finished;
	public function listAnimations():Array<String> return animation.getNameList();

	public function playAnimation(name:String, restart:Bool = false, ignoreOther:Bool = false, reverse:Bool = false):Void
	{
		animation.play(name, restart, reverse);
	}

	/** Alias: los scripts convertidos reemplazan `.playAnimation(` por `.playAnim(`. */
	public function playAnim(name:String, restart:Bool = false, reverse:Bool = false, frame:Int = 0):Void
	{
		animation.play(name, restart, reverse, frame);
	}
}

// ------------------------------------------------------------------ FunkinSound
@:keep
class VSFunkinSound
{
	public static function playOnce(key:String, volume:Float = 1.0, ?onComplete:Void->Void, ?onLoad:Void->Void, important:Bool = false):FlxSound
	{
		var snd:FlxSound = FlxG.sound.play(Paths.sound(key), volume, false, null, true, onComplete);
		if (onLoad != null) onLoad();
		return snd;
	}

	public static function playMusic(key:String, ?params:Dynamic):Bool
	{
		var vol:Float = 1.0;
		var looped:Bool = true;
		if (params != null)
		{
			if (Reflect.hasField(params, 'startingVolume')) vol = Reflect.field(params, 'startingVolume');
			if (Reflect.hasField(params, 'loop')) looped = Reflect.field(params, 'loop');
		}
		FlxG.sound.playMusic(Paths.music(key), vol, looped);
		return true;
	}

	public static function load(sound:Dynamic, volume:Float = 1.0, looped:Bool = false, autoDestroy:Bool = false, autoPlay:Bool = false, ?onComplete:Void->Void,
			?onLoad:Void->Void):FlxSound
	{
		var snd:FlxSound = FlxG.sound.load(sound, volume, looped, autoDestroy, autoPlay, null, onComplete);
		if (onLoad != null) onLoad();
		return snd;
	}

	public static function stopAllAudio(musicToo:Bool = false, persistToo:Bool = false):Void
	{
		for (snd in FlxG.sound.list.members)
			if (snd != null && (persistToo || !snd.persist)) snd.stop();
		if (musicToo && FlxG.sound.music != null) FlxG.sound.music.stop();
	}
}

// ------------------------------------------------------------------ Preferences
@:keep
class VSPreferences
{
	public static var downscroll(get, set):Bool;
	public static var flashingLights(get, set):Bool;
	public static var zoomCamera(get, set):Bool;
	public static var shaders(get, set):Bool;
	public static var antialiasing(get, set):Bool;
	public static var lowQuality(get, set):Bool;
	public static var autoPause(get, set):Bool;
	public static var framerate(get, set):Int;
	public static var globalOffset(get, set):Int;
	public static var naughtyness(get, never):Bool;
	public static var useShaders(get, never):Bool;
	public static var useAntialiasing(get, never):Bool;
	public static var subtitles(get, never):Bool;

	static function get_downscroll():Bool return ClientPrefs.data.downScroll;
	static function set_downscroll(v:Bool):Bool return ClientPrefs.data.downScroll = v;
	static function get_flashingLights():Bool return ClientPrefs.data.flashing;
	static function set_flashingLights(v:Bool):Bool return ClientPrefs.data.flashing = v;
	static function get_zoomCamera():Bool return ClientPrefs.data.camZooms;
	static function set_zoomCamera(v:Bool):Bool return ClientPrefs.data.camZooms = v;
	static function get_shaders():Bool return ClientPrefs.data.shaders;
	static function set_shaders(v:Bool):Bool return ClientPrefs.data.shaders = v;
	static function get_antialiasing():Bool return ClientPrefs.data.antialiasing;
	static function set_antialiasing(v:Bool):Bool return ClientPrefs.data.antialiasing = v;
	static function get_lowQuality():Bool return ClientPrefs.data.lowQuality;
	static function set_lowQuality(v:Bool):Bool return ClientPrefs.data.lowQuality = v;
	static function get_autoPause():Bool return ClientPrefs.data.autoPause;
	static function set_autoPause(v:Bool):Bool return ClientPrefs.data.autoPause = v;
	static function get_framerate():Int return ClientPrefs.data.framerate;
	static function set_framerate(v:Int):Int return ClientPrefs.data.framerate = v;
	static function get_globalOffset():Int return ClientPrefs.data.noteOffset;
	static function set_globalOffset(v:Int):Int return ClientPrefs.data.noteOffset = v;
	static function get_naughtyness():Bool return true;
	static function get_useShaders():Bool return ClientPrefs.data.shaders;
	static function get_useAntialiasing():Bool return ClientPrefs.data.antialiasing;
	static function get_subtitles():Bool return false;
}

// ------------------------------------------------------------------ Constants / MathUtil
@:keep
class VSConstants
{
	public static final HEALTH_MAX:Float = 2.0;
	public static final HEALTH_MIN:Float = 0.0;
	public static final HEALTH_STARTING:Float = 1.0;
	public static final DEFAULT_BOP_INTENSITY:Float = 1.015;
	public static final DEFAULT_ZOOM_RATE:Int = 4;
	public static final DEFAULT_ZOOM_OFFSET:Int = 0;
	public static final STEPS_PER_BEAT:Int = 4;
	public static final BEATS_PER_MEASURE:Int = 4;
	public static final MS_PER_SEC:Int = 1000;
	public static final SECS_PER_MIN:Int = 60;
	public static final DEFAULT_DIFFICULTY:String = 'normal';
	public static final DEFAULT_VARIATION:String = 'default';
	public static final DEFAULT_STAGE:String = 'mainStage';
	public static final DEFAULT_CHARACTER:String = 'bf';
	public static final COLOR_HEALTH_BAR_RED:Int = 0xFFFF0000;
	public static final COLOR_HEALTH_BAR_GREEN:Int = 0xFF66FF33;
}

@:keep
class VSMathUtil
{
	public static function lerp(base:Float, target:Float, ratio:Float):Float return FlxMath.lerp(base, target, ratio);

	public static function smoothLerpPrecision(base:Float, target:Float, deltaTime:Float, duration:Float, precision:Float = 1 / 100):Float
	{
		if (base == target) return target;
		var result:Float = FlxMath.lerp(base, target, 1 - Math.pow(precision, deltaTime / duration));
		if (Math.abs(result - target) < (precision * target)) result = target;
		return result;
	}

	public static function smoothLerpDecay(base:Float, target:Float, deltaTime:Float, halfLife:Float):Float
	{
		if (base == target) return target;
		return FlxMath.lerp(base, target, 1 - Math.pow(2, -deltaTime / halfLife));
	}

	public static function clamp(value:Float, min:Float, max:Float):Float return Math.max(min, Math.min(max, value));
	public static function easeInOutCirc(x:Float):Float
	{
		if (x <= 0.0) return 0.0;
		if (x >= 1.0) return 1.0;
		return (x < 0.5) ? (1 - Math.sqrt(1 - Math.pow(2 * x, 2))) / 2 : (Math.sqrt(1 - Math.pow(-2 * x + 2, 2)) + 1) / 2;
	}
}

// ------------------------------------------------------------------ eventos de script
/** Construye los objetos `event` que reciben los callbacks de V-Slice (`onNoteHit(event)`, etc.). */
@:keep
class VSEvents
{
	public static function make(?fields:Dynamic):Dynamic
	{
		var e:Dynamic = {eventCanceled: false, shouldPropagate: true};
		Reflect.setField(e, 'cancelEvent', function():Void Reflect.setField(e, 'eventCanceled', true));
		Reflect.setField(e, 'stopPropagation', function():Void Reflect.setField(e, 'shouldPropagate', false));
		if (fields != null)
			for (f in Reflect.fields(fields))
				Reflect.setField(e, f, Reflect.field(fields, f));
		return e;
	}

	/** Nota de Psych -> `event.note` con la forma de V-Slice (`note.noteData.getDirection()`, etc.). */
	public static function note(n:Dynamic, ?isHit:Bool = true):Dynamic
	{
		var dir:Int = (n != null && n.noteData != null) ? Std.int(n.noteData) : 0;
		var mustPress:Bool = (n != null && n.mustPress == true);
		var strumTime:Float = (n != null && n.strumTime != null) ? n.strumTime : 0;
		var length:Float = (n != null && n.sustainLength != null) ? n.sustainLength : 0;
		var kind:String = (n != null && n.noteType != null) ? Std.string(n.noteType) : '';

		var noteData:Dynamic = {
			data: mustPress ? dir : dir + 4,
			time: strumTime,
			length: length,
			kind: kind,
			getDirection: function():Int return dir,
			getStrumlineIndex: function():Int return mustPress ? 0 : 1,
			getMustHitNote: function():Bool return mustPress,
			getStrumTime: function():Float return strumTime
		};
		var wrapped:Dynamic = {
			noteData: noteData,
			direction: dir,
			strumTime: strumTime,
			original: n,
			hasMissed: !isHit
		};
		return make({
			note: wrapped,
			comboCount: (PlayState.instance != null) ? PlayState.instance.combo : 0,
			judgement: (n != null && n.rating != null) ? Std.string(n.rating) : 'sick',
			healthChange: 0,
			score: 0,
			isComboBreak: false,
			playSound: true,
			doesNotesplash: true
		});
	}

	public static function ghostMiss(direction:Int):Dynamic
	{
		return make({dir: direction, direction: direction, hasPossibleNotes: false, healthChange: 0, scoreChange: 0, playAnim: true, playSound: true});
	}

	public static function songEvent(name:String, value1:Dynamic, value2:Dynamic):Dynamic
	{
		return make({
			event: {
				eventKind: name,
				value: {value1: value1, value2: value2, v1: value1, v2: value2},
				time: Conductor.songPosition
			}
		});
	}
}
