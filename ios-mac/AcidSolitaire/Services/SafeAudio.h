// AVAudioEngine and AVAudioPlayerNode report some failures by raising an Objective-C exception, which Swift
// can't catch: after a Mac sleeps and wakes, or the audio device changes, -[AVAudioPlayerNode play] can throw
// and take the whole app down. These wrappers catch it so a lost sound is just a lost sound.
#import <AVFoundation/AVFoundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Stops the voice, schedules the buffer at the given volume and plays it. NO if AVFoundation refused.
BOOL ACSPlayBuffer(AVAudioPlayerNode *voice, AVAudioPCMBuffer *buffer, float volume);

/// Starts the engine. NO if it wouldn't start (or threw).
BOOL ACSStartEngine(AVAudioEngine *engine);

/// Stops the engine without letting an exception escape.
void ACSStopEngine(AVAudioEngine *engine);

/// Reconnects each player to the engine's main mixer in the given format. NO if AVFoundation refused.
BOOL ACSReconnect(AVAudioEngine *engine, NSArray<AVAudioPlayerNode *> *voices, AVAudioFormat *format);

NS_ASSUME_NONNULL_END
