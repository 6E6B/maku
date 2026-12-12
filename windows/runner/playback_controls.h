#ifndef RUNNER_PLAYBACK_CONTROLS_H_
#define RUNNER_PLAYBACK_CONTROLS_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

#include <memory>

class PlaybackControls {
 public:
  PlaybackControls(HWND window, flutter::BinaryMessenger* messenger);
  ~PlaybackControls();

  bool HandleMessage(UINT message, WPARAM action, LPARAM position);

 private:
  class State;
  std::unique_ptr<State> state_;
};

#endif  // RUNNER_PLAYBACK_CONTROLS_H_
