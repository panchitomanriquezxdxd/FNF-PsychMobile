package backend;

#if MODS_ALLOWED
import haxe.Json;
import haxe.io.Path;

import backend.Song;
import backend.VSliceScript;
import backend.VSliceScript.VSliceScriptInfo;
import states.editors.content.VSlice;

/**
 * Soporte de mods de V-Slice (FNF oficial) dentro de Psych Engine.
 *
 * Al iniciar el juego recorre `mods/` y, por cada carpeta que parezca un mod de V-Slice
 * (tiene `_polymod_meta.json` o `data/songs/<id>/<id>-metadata.json`), la convierte
 * una sola vez al formato de Psych Engine:
 *
 *  - `_polymod_meta.json`            -> `pack.json` (+ `pack.png` desde `_polymod_icon.png`)
 *  - `data/songs/<id>/*-chart.json`  -> `data/<id>/<id>[-dificultad].json` (+ `events.json`)
 *  - `data/levels/<id>.json`         -> `weeks/<id>.json`
 *  - `data/characters/<id>.json`     -> `characters/<id>.json`
 *
 * Los assets (images, songs, sounds, music, videos...) usan las mismas carpetas en ambos
 * formatos, por eso no hace falta moverlos. Nunca se sobreescribe un archivo que ya exista,
 * asi que se puede retocar el resultado a mano. Para volver a convertir un mod hay que borrar
 * el archivo `.vslice_converted` de su carpeta.
 *
 *  - `data/stages/<id>.json`         -> `stages/<id>.json` (props como `objects` de Psych)
 *  - scripts `.hxc` (en `scripts/` o `data/`), segun la clase que extiendan:
 *      Stage -> `stages/<id>.hx`, Song -> `data/<cancion>/<Clase>.hx`,
 *      *Character -> `characters/<id>.hx`, Module -> `scripts/vslice_<id>.hx`
 *    (ver `VSliceScript`: es una traduccion best-effort sobre Iris, no Polymod real)
 *
 * Limitacion: solo se traduce la API de scripting mas comun de V-Slice; clases propias de V-Slice
 * (FunkinSound, FlxAtlasSprite, etc.) no existen en Psych y daran error en el log del script.
 */
class VSliceMods
{
	static final MARKER:String = '.vslice_converted';
	static final DEFAULT_WEEK_COLOR:Array<Int> = [146, 113, 253];

	/** Llamar una vez al iniciar el juego, antes de `Mods.pushGlobalMods()`. */
	public static function convertAll():Void
	{
		try
		{
			for (mod in Mods.getModDirectories())
			{
				var folder:String = Paths.mods(mod);
				if (!FileSystem.isDirectory(folder) || FileSystem.exists('$folder/$MARKER')) continue;
				if (!isVSliceMod(folder)) continue;

				trace('[VSliceMods] convirtiendo mod "$mod"...');
				try
				{
					convertMod(mod, folder);
					File.saveContent('$folder/$MARKER', 'converted');
				}
				catch (e:Dynamic)
				{
					trace('[VSliceMods] error convirtiendo "$mod": $e');
				}
			}
		}
		catch (e:Dynamic)
		{
			trace('[VSliceMods] error: $e');
		}
	}

	public static function isVSliceMod(folder:String):Bool
	{
		if (FileSystem.exists('$folder/_polymod_meta.json')) return true;

		var songsDir:String = '$folder/data/songs';
		if (FileSystem.exists(songsDir) && FileSystem.isDirectory(songsDir))
		{
			for (song in FileSystem.readDirectory(songsDir))
				if (FileSystem.exists('$songsDir/$song/$song-metadata.json')) return true;
		}
		return false;
	}

	static function convertMod(mod:String, folder:String):Void
	{
		convertPack(mod, folder);

		var opponents:Map<String, String> = new Map<String, String>();
		var difficulties:Map<String, Array<String>> = new Map<String, Array<String>>();
		convertSongs(folder, opponents, difficulties);
		convertCharacters(folder);
		convertLevels(mod, folder, opponents, difficulties);
		convertStages(folder);
		convertScripts(folder);
	}

	// ---------------------------------------------------------------- stages
	static function convertStages(folder:String):Void
	{
		var dir:String = '$folder/data/stages';
		if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;

		for (file in FileSystem.readDirectory(dir))
		{
			if (Path.extension(file) != 'json') continue;

			var id:String = Path.withoutExtension(file);
			var out:String = '$folder/stages/$id.json';
			if (FileSystem.exists(out)) continue;

			try
			{
				var src:Dynamic = Json.parse(File.getContent('$dir/$file'));
				var result = VSliceScript.convertStage(id, src);

				ensureDir('$folder/stages');
				File.saveContent(out, Json.stringify(result.stage, null, '\t'));

				if (result.danceScript != null)
				{
					ensureDir('$folder/scripts');
					var dancePath:String = '$folder/scripts/vslice_dance_$id.hx';
					if (!FileSystem.exists(dancePath)) File.saveContent(dancePath, result.danceScript);
				}
			}
			catch (e:Dynamic)
			{
				trace('[VSliceMods] no se pudo convertir el stage "$id": $e');
			}
		}
	}

	// ---------------------------------------------------------------- scripts .hxc
	static function convertScripts(folder:String):Void
	{
		var files:Array<String> = [];
		collectHxc('$folder/scripts', files);
		collectHxc('$folder/data', files);

		for (path in files)
		{
			try
			{
				var src:String = File.getContent(path);
				var info:VSliceScriptInfo = VSliceScript.analyze(src);
				if (info == null)
				{
					trace('[VSliceMods] script no reconocido (se omite): $path');
					continue;
				}

				var out:String = switch (info.kind)
				{
					case 'stage': ensureDir('$folder/stages'); '$folder/stages/${info.id}.hx';
					case 'character': ensureDir('$folder/characters'); '$folder/characters/${info.id}.hx';
					case 'song':
						var songDir:String = '$folder/data/' + Paths.formatToSongPath(info.id);
						ensureDir(songDir);
						'$songDir/vslice_${info.className}.hx';
					default: ensureDir('$folder/scripts'); '$folder/scripts/vslice_${info.className}.hx';
				}
				if (FileSystem.exists(out)) continue;

				File.saveContent(out, VSliceScript.transpile(src, info));
			}
			catch (e:Dynamic)
			{
				trace('[VSliceMods] no se pudo convertir el script "$path": $e');
			}
		}
	}

	static function collectHxc(dir:String, into:Array<String>):Void
	{
		if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;
		for (entry in FileSystem.readDirectory(dir))
		{
			var full:String = '$dir/$entry';
			if (FileSystem.isDirectory(full)) collectHxc(full, into);
			else if (Path.extension(entry) == 'hxc') into.push(full);
		}
	}

	static function ensureDir(dir:String):Void
	{
		if (!FileSystem.exists(dir)) FileSystem.createDirectory(dir);
	}

	// ---------------------------------------------------------------- pack.json
	static function convertPack(mod:String, folder:String):Void
	{
		var meta:Dynamic = readJson('$folder/_polymod_meta.json');

		if (!FileSystem.exists('$folder/pack.json'))
		{
			var name:String = (meta != null && meta.title != null) ? Std.string(meta.title) : mod;
			var desc:String = (meta != null && meta.description != null) ? Std.string(meta.description) : 'Mod de V-Slice';
			var pack:Dynamic = {
				name: name,
				description: desc,
				restart: false,
				runsGlobally: false,
				color: [170, 0, 255]
			};
			File.saveContent('$folder/pack.json', Json.stringify(pack, null, '\t'));
		}

		if (!FileSystem.exists('$folder/pack.png') && FileSystem.exists('$folder/_polymod_icon.png'))
			File.copy('$folder/_polymod_icon.png', '$folder/pack.png');
	}

	// ---------------------------------------------------------------- canciones
	static function convertSongs(folder:String, opponents:Map<String, String>, difficulties:Map<String, Array<String>>):Void
	{
		var songsDir:String = '$folder/data/songs';
		if (!FileSystem.exists(songsDir) || !FileSystem.isDirectory(songsDir)) return;

		for (song in FileSystem.readDirectory(songsDir))
		{
			var dir:String = '$songsDir/$song';
			if (!FileSystem.isDirectory(dir)) continue;

			var metadataPath:String = '$dir/$song-metadata.json';
			var chartPath:String = '$dir/$song-chart.json';
			if (!FileSystem.exists(metadataPath) || !FileSystem.exists(chartPath)) continue;

			var songPath:String = Paths.formatToSongPath(song);
			var outDir:String = '$folder/data/$songPath';
			try
			{
				var chart:VSliceChart = cast Json.parse(File.getContent(chartPath));
				var metadata:VSliceMetadata = cast Json.parse(File.getContent(metadataPath));
				var pack:PsychPackage = VSlice.convertToPsych(chart, metadata);

				if (!FileSystem.exists(outDir)) FileSystem.createDirectory(outDir);

				var diffNames:Array<String> = [];
				for (diff => swagSong in pack.difficulties)
				{
					var postfix:String = Paths.formatToSongPath(diff) == 'normal' ? '' : '-' + Paths.formatToSongPath(diff);
					var out:String = '$outDir/$songPath$postfix.json';
					if (!FileSystem.exists(out))
						File.saveContent(out, Json.stringify({song: swagSong}, null, '\t'));
				}
				for (diff in metadata.playData.difficulties) diffNames.push(capitalize(diff));

				if (pack.events != null && !FileSystem.exists('$outDir/events.json'))
					File.saveContent('$outDir/events.json', Json.stringify({song: pack.events}, null, '\t'));

				opponents.set(songPath, metadata.playData.characters.opponent);
				difficulties.set(songPath, diffNames);
			}
			catch (e:Dynamic)
			{
				trace('[VSliceMods] no se pudo convertir la cancion "$song": $e');
			}
		}
	}

	// ---------------------------------------------------------------- personajes
	static function convertCharacters(folder:String):Void
	{
		var dir:String = '$folder/data/characters';
		if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;

		var outDir:String = '$folder/characters';
		for (file in FileSystem.readDirectory(dir))
		{
			if (Path.extension(file) != 'json') continue;

			var id:String = Path.withoutExtension(file);
			var out:String = '$outDir/$id.json';
			if (FileSystem.exists(out)) continue;

			try
			{
				var src:Dynamic = Json.parse(File.getContent('$dir/$file'));
				var psychChar:Dynamic = convertCharacter(id, src);
				if (psychChar == null) continue;

				if (!FileSystem.exists(outDir)) FileSystem.createDirectory(outDir);
				File.saveContent(out, Json.stringify(psychChar, null, '\t'));
			}
			catch (e:Dynamic)
			{
				trace('[VSliceMods] no se pudo convertir el personaje "$id": $e');
			}
		}
	}

	static function convertCharacter(id:String, src:Dynamic):Dynamic
	{
		if (src == null || src.assetPath == null) return null;

		var animations:Array<Dynamic> = [];
		var srcAnims:Array<Dynamic> = (src.animations != null) ? cast src.animations : [];
		for (anim in srcAnims)
		{
			var offsets:Array<Dynamic> = (anim.offsets != null) ? cast anim.offsets : [0, 0];
			var indices:Array<Dynamic> = (anim.frameIndices != null) ? cast anim.frameIndices : [];
			animations.push({
				anim: anim.name,
				name: (anim.prefix != null) ? anim.prefix : '',
				fps: (anim.frameRate != null) ? Std.int(anim.frameRate) : 24,
				loop: (anim.looped == true),
				indices: indices,
				offsets: [
					Std.int(offsets.length > 0 ? offsets[0] : 0),
					Std.int(offsets.length > 1 ? offsets[1] : 0)
				]
			});
		}

		var position:Array<Dynamic> = (src.offsets != null) ? cast src.offsets : [0, 0];
		var camera:Array<Dynamic> = (src.cameraOffsets != null) ? cast src.cameraOffsets : [0, 0];

		var icon:String = id;
		if (src.healthIcon != null && src.healthIcon.id != null) icon = Std.string(src.healthIcon.id);

		return {
			animations: animations,
			image: Std.string(src.assetPath),
			scale: (src.scale != null) ? src.scale : 1,
			sing_duration: (src.singTime != null) ? src.singTime : 4,
			healthicon: icon,
			position: [position.length > 0 ? position[0] : 0, position.length > 1 ? position[1] : 0],
			camera_position: [camera.length > 0 ? camera[0] : 0, camera.length > 1 ? camera[1] : 0],
			flip_x: (src.flipX == true),
			no_antialiasing: (src.isPixel == true),
			healthbar_colors: [161, 161, 161],
			vocals_file: id
		};
	}

	// ---------------------------------------------------------------- niveles -> weeks
	static function convertLevels(mod:String, folder:String, opponents:Map<String, String>, difficulties:Map<String, Array<String>>):Void
	{
		var dir:String = '$folder/data/levels';
		if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;

		var outDir:String = '$folder/weeks';
		for (file in FileSystem.readDirectory(dir))
		{
			if (Path.extension(file) != 'json') continue;

			var id:String = Path.withoutExtension(file);
			var out:String = '$outDir/$id.json';
			if (FileSystem.exists(out)) continue;

			try
			{
				var level:Dynamic = Json.parse(File.getContent('$dir/$file'));
				var songIds:Array<Dynamic> = (level.songs != null) ? cast level.songs : [];
				if (songIds.length < 1) continue;

				var songs:Array<Dynamic> = [];
				var diffs:Array<String> = null;
				for (songId in songIds)
				{
					var songPath:String = Paths.formatToSongPath(Std.string(songId));
					var icon:String = opponents.exists(songPath) ? opponents.get(songPath) : 'face';
					songs.push([Std.string(songId), icon, DEFAULT_WEEK_COLOR]);
					if (diffs == null && difficulties.exists(songPath)) diffs = difficulties.get(songPath);
				}

				var title:String = (level.title != null) ? Std.string(level.title) : id;
				var week:Dynamic = {
					songs: songs,
					weekCharacters: ['', 'bf', 'gf'],
					weekBackground: '',
					weekBefore: '',
					storyName: title,
					weekName: title,
					startUnlocked: true,
					hiddenUntilUnlocked: false,
					hideStoryMode: false,
					hideFreeplay: false,
					difficulties: (diffs != null) ? diffs.join(', ') : ''
				};

				if (!FileSystem.exists(outDir)) FileSystem.createDirectory(outDir);
				File.saveContent(out, Json.stringify(week, null, '\t'));
			}
			catch (e:Dynamic)
			{
				trace('[VSliceMods] no se pudo convertir el nivel "$id": $e');
			}
		}
	}

	// ---------------------------------------------------------------- utilidades
	static function readJson(path:String):Dynamic
	{
		if (!FileSystem.exists(path)) return null;
		try
		{
			return Json.parse(File.getContent(path));
		}
		catch (e:Dynamic)
		{
			trace('[VSliceMods] json invalido "$path": $e');
			return null;
		}
	}

	static function capitalize(s:String):String
	{
		if (s == null || s.length < 1) return s;
		return s.charAt(0).toUpperCase() + s.substr(1);
	}
}
#end
