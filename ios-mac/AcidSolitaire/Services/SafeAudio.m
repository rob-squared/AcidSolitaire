#import "SafeAudio.h"

BOOL ACSPlayBuffer(AVAudioPlayerNode *voice, AVAudioPCMBuffer *buffer, float volume) {
    @try {
        if (voice.engine == nil || !voice.engine.isRunning) return NO;
        [voice stop];
        voice.volume = volume;
        [voice scheduleBuffer:buffer atTime:nil options:0 completionHandler:nil];
        [voice play];
        return YES;
    } @catch (NSException *e) {
        NSLog(@"AcidSolitaire: sound skipped (%@: %@)", e.name, e.reason);
        return NO;
    }
}

BOOL ACSStartEngine(AVAudioEngine *engine) {
    @try {
        if (engine.isRunning) return YES;
        NSError *error = nil;
        return [engine startAndReturnError:&error] && engine.isRunning;
    } @catch (NSException *e) {
        NSLog(@"AcidSolitaire: audio engine didn't start (%@: %@)", e.name, e.reason);
        return NO;
    }
}

void ACSStopEngine(AVAudioEngine *engine) {
    @try { [engine stop]; } @catch (NSException *e) { }
}

BOOL ACSReconnect(AVAudioEngine *engine, NSArray<AVAudioPlayerNode *> *voices, AVAudioFormat *format) {
    @try {
        for (AVAudioPlayerNode *v in voices) {
            [engine disconnectNodeOutput:v];
            [engine connect:v to:engine.mainMixerNode format:format];
        }
        [engine prepare];
        return YES;
    } @catch (NSException *e) {
        NSLog(@"AcidSolitaire: couldn't reconnect sound (%@: %@)", e.name, e.reason);
        return NO;
    }
}
