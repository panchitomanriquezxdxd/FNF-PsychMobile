package backend;

import haxe.Json;

typedef VSliceScriptInfo =
{
	var kind:String; // 'stage' | 'song' | 'character' | 'module'
	var id:String;
	var className:String;
}

/**
 * Capa de compatibilidad V-Slice -> Psych Engine.
 *
 * Funciona en tiempo de conversion (ver `VSliceMods`): no toca el runtime de Psych.
 *  - `convertStage`: stage JSON de V-Slice -> stage JSON de Psych (`objects`) + script de baile de props.
 *  - `transpile`:    script `.hxc` de V-Slice -> script `.hx` de Psych (Iris).
 *
 * Esta clase no depende de nada de Psych para poder probarse sola.
 */
class VSliceScript
{
	// ------------------------------------------------------------------ deteccion
	public static function analyze(src:String):Null<VSliceScriptInfo>
	{
		var cls:EReg = new EReg('class\\s+(\\w+)\\s+extends\\s+(\\w+)', '');
		if (!cls.match(src)) return null;

		var className:String = cls.matched(1);
		var parent:String = cls.matched(2);

		var superId:EReg = new EReg('super\\s*\\(\\s*[\'"]([^\'"]+)[\'"]', '');
		var id:String = superId.match(src) ? superId.matched(1) : className;

		var kind:String = switch (parent)
		{
			case 'Stage': 'stage';
			case 'Song': 'song';
			case 'Module': 'module';
			default: StringTools.endsWith(parent, 'Character') ? 'character' : null;
		}
		if (kind == null) return null;
		return {kind: kind, id: id, className: className};
	}

	// ------------------------------------------------------------------ transpilador .hxc -> .hx
	/** Tabla: nombre V-Slice -> [nombre Psych, parametros Psych, expresion del `event`]. */
	static final DIRECT:Map<String, Array<String>> = [
		'onCreate' => ['onCreate', '', 'VSEvents.make()'],
		'onUpdate' => ['onUpdate', 'elapsed', 'VSEvents.make({elapsed: elapsed})'],
		'onBeatHit' => ['onBeatHit', '', 'VSEvents.make({beat: curBeat, step: curStep})'],
		'onStepHit' => ['onStepHit', '', 'VSEvents.make({beat: curBeat, step: curStep})'],
		'onSongStart' => ['onSongStart', '', 'VSEvents.make()'],
		'onSongEnd' => ['onEndSong', '', 'VSEvents.make()'],
		'onCountdownStart' => ['onStartCountdown', '', 'VSEvents.make()'],
		'onGameOver' => ['onGameOver', '', 'VSEvents.make()'],
		'onPause' => ['onPause', '', 'VSEvents.make()'],
		'onResume' => ['onResume', '', 'VSEvents.make()'],
		'onDestroy' => ['onDestroy', '', 'VSEvents.make()']
	];

	/** Callbacks de V-Slice que en Psych son varios: se renombran a `__vs_x` y se agregan envoltorios. */
	static final WRAPPED:Map<String, Array<String>> = [
		// nombre V-Slice => envoltorios Psych "firma=expresion del event"
		'onNoteHit' => ['goodNoteHit(note)=VSEvents.note(note, true)', 'opponentNoteHit(note)=VSEvents.note(note, true)'],
		'onNoteMiss' => ['noteMiss(note)=VSEvents.note(note, false)'],
		'onNoteGhostMiss' => ['noteMissPress(direction)=VSEvents.ghostMiss(direction)'],
		'onSongEvent' => ['onEvent(name, value1, value2)=VSEvents.songEvent(name, value1, value2)']
	];

	public static function transpile(src:String, info:VSliceScriptInfo):String
	{
		var code:String = src;
		code = StringTools.replace(code, '\r\n', '\n');

		// 1. quitar el envoltorio `class X extends Y { ... }`
		var cls:EReg = new EReg('class\\s+\\w+\\s+extends\\s+\\w+\\s*\\{', '');
		if (cls.match(code))
		{
			var before:String = cls.matchedLeft();
			var body:String = cls.matchedRight();
			var last:Int = body.lastIndexOf('}');
			if (last >= 0) body = body.substr(0, last) + body.substr(last + 1);
			code = before + body;
		}

		// 2. imports de V-Slice (funkin.*) y constructor
		code = new EReg('import\\s+funkin\\.[^;]*;[ \\t]*\\n?', 'g').replace(code, '');
		code = removeFunction(code, 'new');

		// 3. APIs de V-Slice -> equivalentes de Psych
		code = new EReg('super\\s*\\.\\s*\\w+\\s*\\([^;]*\\)\\s*;', 'g').replace(code, '');
		code = new EReg('\\.characterId\\b', 'g').replace(code, '.curCharacter');
		code = new EReg('\\.playAnimation\\s*\\(', 'g').replace(code, '.playAnim(');
		code = new EReg('\\.getCurrentAnimation\\s*\\(\\s*\\)', 'g').replace(code, '.animation.curAnim.name');
		code = new EReg('\\bthis\\.', 'g').replace(code, info.kind == 'character' ? '__self().' : '');

		// 4. modificadores que Iris no necesita
		code = new EReg('\\b(?:override|public|private|static)\\s+(?=function|var|final|inline)', 'g').replace(code, '');

		// 5. callbacks: renombrar y adaptar el parametro `event`
		var wrappers:Array<String> = [];
		var head:EReg = new EReg('function\\s+(\\w+)\\s*\\(([^)]*)\\)\\s*(?::\\s*[\\w.<>]+\\s*)?\\{', 'g');
		code = head.map(code, function(r:EReg):String
		{
			var name:String = r.matched(1);
			var param:String = StringTools.trim(r.matched(2).split(':')[0]);
			if (StringTools.startsWith(param, '?')) param = param.substr(1);

			if (DIRECT.exists(name))
			{
				var d:Array<String> = DIRECT.get(name);
				var out:String = 'function ${d[0]}(${d[1]}) {';
				if (param != '') out += ' var $param = ${d[2]};';
				return out;
			}
			if (WRAPPED.exists(name))
			{
				for (w in WRAPPED.get(name))
				{
					var eq:Int = w.indexOf('=');
					var sig:String = w.substr(0, eq);
					var evt:String = w.substr(eq + 1);
					wrappers.push('function $sig { __vs_$name($evt); }');
				}
				return 'function __vs_$name($param) {';
			}
			return r.matched(0);
		});

		// 6. prelude + envoltorios
		var out:StringBuf = new StringBuf();
		out.add('// Convertido automaticamente desde V-Slice (${info.kind}: ${info.id}). Puedes editarlo a mano.\n');
		out.add(prelude(info));
		out.add('\n');
		out.add(code);
		out.add('\n\n');
		for (w in wrappers) out.add(w + '\n');
		return out.toString();
	}

	static function prelude(info:VSliceScriptInfo):String
	{
		var p:StringBuf = new StringBuf();
		// Estas dos clases chocan con las de Psych: dentro de este script se usan las de V-Slice (ver VSliceAPI).
		p.add("var Conductor = VSConductor;\n");
		p.add("var PlayState = VSPlayState;\n");
		// Metodos que en V-Slice pertenecen a la clase Stage (this.*)
		p.add("function getBoyfriend(pop) { return VSPlayState.instance.currentStage.getBoyfriend(); }\n");
		p.add("function getPlayer(pop) { return VSPlayState.instance.currentStage.getBoyfriend(); }\n");
		p.add("function getDad(pop) { return VSPlayState.instance.currentStage.getDad(); }\n");
		p.add("function getOpponent(pop) { return VSPlayState.instance.currentStage.getDad(); }\n");
		p.add("function getGirlfriend(pop) { return VSPlayState.instance.currentStage.getGirlfriend(); }\n");
		p.add("function getCharacter(id) { return VSPlayState.instance.currentStage.getCharacter(id); }\n");
		p.add("function getNamedProp(name) { return VSPlayState.instance.currentStage.getNamedProp(name); }\n");
		p.add("function addProp(prop, name) { VSPlayState.instance.currentStage.addProp(prop, name); }\n");
		p.add("function addBopper(prop, name) { VSPlayState.instance.currentStage.addProp(prop, name); }\n");
		p.add("function refresh() {}\n");
		if (info.kind == 'character')
		{
			p.add("var __ID = '" + info.id + "';\n");
			p.add("function __self() {\n");
			p.add("\tvar g = VSPlayState.instance.game;\n");
			p.add("\tif (g.boyfriend != null && g.boyfriend.curCharacter == __ID) return g.boyfriend;\n");
			p.add("\tif (g.dad != null && g.dad.curCharacter == __ID) return g.dad;\n");
			p.add("\treturn g.gf;\n");
			p.add("}\n");
		}
		return p.toString();
	}

	/** Quita `function <name>(...) { ... }` contando llaves (sin tocar el resto). */
	public static function removeFunction(code:String, name:String):String
	{
		var r:EReg = new EReg('(?:(?:override|public|private)\\s+)*function\\s+' + name + '\\s*\\([^)]*\\)\\s*(?::\\s*[\\w.<>]+\\s*)?\\{', '');
		if (!r.match(code)) return code;

		var start:Int = r.matchedPos().pos;
		var i:Int = r.matchedPos().pos + r.matchedPos().len;
		var depth:Int = 1;
		while (i < code.length && depth > 0)
		{
			var c:String = code.charAt(i);
			if (c == '{') depth++;
			else if (c == '}') depth--;
			i++;
		}
		return code.substr(0, start) + code.substr(i);
	}

	// ------------------------------------------------------------------ stages JSON
	// Diferencia tipica entre la posicion de un personaje en V-Slice (pies, centro) y la de Psych (esquina sup. izq.).
	static final CHAR_OFFSET:Map<String, Array<Float>> = ['bf' => [-219, -785], 'dad' => [-235, -785], 'gf' => [-351, -657]];

	/**
	 * Convierte un stage de V-Slice (`data/stages/<id>.json`) a stage de Psych.
	 * Devuelve `{stage, danceScript}`; `danceScript` es null si ningun prop baila.
	 */
	public static function convertStage(id:String, src:Dynamic):{stage:Dynamic, danceScript:Null<String>}
	{
		var items:Array<{z:Float, order:Int, obj:Dynamic}> = [];
		var usedNames:Map<String, Bool> = new Map<String, Bool>();
		var dances:Array<String> = [];
		var order:Int = 0;

		var props:Array<Dynamic> = (src.props != null) ? cast src.props : [];
		for (p in props)
		{
			var asset:String = (p.assetPath != null) ? Std.string(p.assetPath) : '';
			var name:String = (p.name != null && Std.string(p.name) != '') ? Std.string(p.name) : 'prop$order';
			while (usedNames.exists(name)) name += '_';
			usedNames.set(name, true);

			var pos:Array<Float> = floats(p.position, [0, 0]);
			var scl:Array<Float> = scaleOf(p.scale);
			var scroll:Array<Float> = floats(p.scroll, [1, 1]);
			var anims:Array<Dynamic> = (p.animations != null) ? cast p.animations : [];

			var obj:Dynamic = {
				name: name,
				x: pos[0],
				y: pos[1],
				scale: scl,
				scroll: scroll,
				color: 'FFFFFF',
				filters: 3
			};
			if (p.alpha != null) Reflect.setField(obj, 'alpha', p.alpha);
			if (p.angle != null) Reflect.setField(obj, 'angle', p.angle);
			if (p.flipX == true) Reflect.setField(obj, 'flipX', true);
			if (p.flipY == true) Reflect.setField(obj, 'flipY', true);
			if (p.isPixel == true) Reflect.setField(obj, 'antialiasing', false);

			if (StringTools.startsWith(asset, '#'))
			{
				// prop de color solido: en Psych un `square` escalado
				Reflect.setField(obj, 'type', 'square');
				Reflect.setField(obj, 'color', asset.substr(1));
			}
			else if (anims.length > 0)
			{
				Reflect.setField(obj, 'type', 'animatedSprite');
				Reflect.setField(obj, 'image', asset);
				var psychAnims:Array<Dynamic> = [];
				for (a in anims)
				{
					var off:Array<Float> = floats(a.offsets, [0, 0]);
					psychAnims.push({
						anim: a.name,
						name: (a.prefix != null) ? a.prefix : a.name,
						fps: (a.frameRate != null) ? Std.int(a.frameRate) : 24,
						loop: (a.looped == true),
						indices: (a.frameIndices != null) ? a.frameIndices : [],
						offsets: [Std.int(off[0]), Std.int(off[1])]
					});
				}
				Reflect.setField(obj, 'animations', psychAnims);
				var first:String = (p.startingAnimation != null) ? Std.string(p.startingAnimation) : Std.string(anims[0].name);
				Reflect.setField(obj, 'firstAnimation', first);

				var every:Float = (p.danceEvery != null) ? p.danceEvery : 0;
				if (every > 0) dances.push("['" + escape(name) + "', " + Std.int(every) + ", '" + escape(first) + "']");
			}
			else
			{
				Reflect.setField(obj, 'type', 'sprite');
				Reflect.setField(obj, 'image', asset);
			}

			items.push({z: (p.zIndex != null) ? p.zIndex : 0, order: order++, obj: obj});
		}

		var charsSrc:Dynamic = (src.characters != null) ? src.characters : {};
		var charPos:Map<String, Array<Float>> = new Map<String, Array<Float>>();
		var charCam:Map<String, Array<Float>> = new Map<String, Array<Float>>();
		var hasGf:Bool = false;
		for (key in ['gf', 'dad', 'bf'])
		{
			var c:Dynamic = Reflect.field(charsSrc, key);
			var type:String = (key == 'bf') ? 'boyfriend' : (key == 'dad' ? 'dad' : 'gf');
			var off:Array<Float> = CHAR_OFFSET.get(key);
			var pos:Array<Float> = (c != null) ? floats(c.position, null) : null;
			if (pos == null) pos = (key == 'bf') ? [989, 885] : (key == 'dad' ? [335, 885] : [751, 787]);
			charPos.set(key, [Math.round(pos[0] + off[0]), Math.round(pos[1] + off[1])]);
			charCam.set(key, (c != null) ? floats(c.cameraOffsets, [0, 0]) : [0, 0]);
			if (key == 'gf' && c != null) hasGf = true;

			var z:Float = (c != null && c.zIndex != null) ? c.zIndex : (key == 'gf' ? 100 : (key == 'dad' ? 200 : 300));
			items.push({z: z, order: order++, obj: {type: type}});
		}

		items.sort(function(a, b) return (a.z != b.z) ? (a.z < b.z ? -1 : 1) : (a.order - b.order));

		var stage:Dynamic = {
			directory: '',
			defaultZoom: (src.cameraZoom != null) ? src.cameraZoom : 1.0,
			stageUI: 'normal',
			boyfriend: charPos.get('bf'),
			girlfriend: charPos.get('gf'),
			opponent: charPos.get('dad'),
			hide_girlfriend: !hasGf,
			camera_boyfriend: charCam.get('bf'),
			camera_opponent: charCam.get('dad'),
			camera_girlfriend: charCam.get('gf'),
			camera_speed: 1,
			objects: items.map(function(i) return i.obj)
		};

		var danceScript:String = null;
		if (dances.length > 0)
		{
			danceScript = "// Props animados del stage V-Slice '" + id + "' (danceEvery)\n"
				+ "var __vsDance = [" + dances.join(', ') + "];\n"
				+ "function onBeatHit() {\n"
				+ "\tif (PlayState.curStage != '" + escape(id) + "') return;\n"
				+ "\tfor (d in __vsDance) {\n"
				+ "\t\tif (curBeat % d[1] == 0) {\n"
				+ "\t\t\tvar s = getVar(d[0]);\n"
				+ "\t\t\tif (s != null && s.animation != null) s.animation.play(d[2], true);\n"
				+ "\t\t}\n"
				+ "\t}\n"
				+ "}\n";
		}
		return {stage: stage, danceScript: danceScript};
	}

	static function floats(v:Dynamic, def:Array<Float>):Array<Float>
	{
		if (v == null) return def;
		var arr:Array<Dynamic> = cast v;
		if (arr.length < 2) return def;
		return [Std.parseFloat(Std.string(arr[0])), Std.parseFloat(Std.string(arr[1]))];
	}

	static function scaleOf(v:Dynamic):Array<Float>
	{
		if (v == null) return [1, 1];
		if (Std.isOfType(v, Array)) return floats(v, [1, 1]);
		var s:Float = Std.parseFloat(Std.string(v));
		return [s, s];
	}

	static function escape(s:String):String
	{
		return StringTools.replace(StringTools.replace(s, '\\', '\\\\'), "'", "\\'");
	}
}
