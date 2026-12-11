"""Regression check for iOS haptics while the timer records microphone input."""

from pathlib import Path
import unittest


class IosHapticsSessionTest(unittest.TestCase):
    def test_recording_session_allows_haptics_before_activation(self):
        source = (Path(__file__).resolve().parents[1] / "ios/Runner/AppDelegate.swift").read_text()
        configure = source.split("private static func configureAudioSession(", 1)[1]
        category = configure.index("try session.setCategory(")
        call = "try session.setAllowHapticsAndSystemSoundsDuringRecording(true)"
        self.assertIn(call, configure)
        haptics = configure.index(call)
        activation = configure.index("try session.setActive(true)")
        self.assertLess(category, haptics)
        self.assertLess(haptics, activation)


if __name__ == "__main__":
    unittest.main()
