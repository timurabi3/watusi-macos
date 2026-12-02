import json
from pathlib import Path
import subprocess
import sys
import tempfile


def run(*arguments):
    return subprocess.run(arguments, check=True, text=True, capture_output=True, timeout=60).stdout


def inspect(path):
    return json.loads(run("ffprobe", "-v", "error", "-show_format", "-show_streams", "-of", "json", str(path)))


def main(splitter):
    with tempfile.TemporaryDirectory() as temporary:
        root = Path(temporary)
        source = root / "Portrait.mp4"
        audio_only = root / "Audio.m4a"
        destination = root / "Status Clips"
        destination.mkdir()
        run("ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=128x192:rate=30",
            "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-t", "5.5",
            "-c:v", "libx264", "-c:a", "aac", str(source))
        run("ffmpeg", "-v", "error", "-i", str(source), "-vn", "-c:a", "copy", str(audio_only))

        clips = [Path(path) for path in run(splitter, str(source), str(destination), "2").splitlines()]
        assert [clip.name for clip in clips] == ["Status-0001.mp4", "Status-0002.mp4", "Status-0003.mp4"], clips
        assert set(destination.iterdir()) == {clips[0].parent}
        durations = []
        for clip, expected_duration in zip(clips, [2.0, 2.0, 1.5]):
            info = inspect(clip)
            video = next(stream for stream in info["streams"] if stream["codec_type"] == "video")
            audio = next(stream for stream in info["streams"] if stream["codec_type"] == "audio")
            assert video["width"] < video["height"], video
            assert video["codec_name"] == "h264" and audio["codec_name"] == "aac"
            assert abs(float(video["duration"]) - expected_duration) < 1 / 30, video
            assert abs(float(audio["duration"]) - expected_duration) < 1 / 30, audio
            durations.append(float(info["format"]["duration"]))

        single = run(splitter, str(source), str(destination), "30").splitlines()
        assert len(single) == 1 and Path(single[0]).name == "Status-0001.mp4", single
        assert abs(float(inspect(single[0])["format"]["duration"]) - 5.5) < 1 / 30
        assert len(list(destination.iterdir())) == 2

        for invalid_source, limit in [(audio_only, "2"), (root / "missing.mp4", "2"), (source, "0")]:
            result = subprocess.run([splitter, str(invalid_source), str(destination), limit],
                                    text=True, capture_output=True, timeout=30)
            assert result.returncode == 1 and not result.stdout and result.stderr, result
        assert set(destination.iterdir()) == {clips[0].parent, Path(single[0]).parent}
        print(f"Status video exports verified with audio and portrait orientation: {durations}")


if __name__ == "__main__":
    main(sys.argv[1])
