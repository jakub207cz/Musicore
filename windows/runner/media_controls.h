#ifndef RUNNER_MEDIA_CONTROLS_H_
#define RUNNER_MEDIA_CONTROLS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

// Ovládání přehrávání ve Windows (System Media Transport Controls):
// mediální klávesy na klávesnici, tlačítka na sluchátkách (Bluetooth),
// panel médií u hlasitosti a na zamykací obrazovce.
//
// Kanál "musicore/media_controls":
//   Dart -> C++: update {title, artist, album, artUri, playing, hasPrevious,
//                hasNext, positionMs, durationMs}, clear
//   C++ -> Dart: button {name}, seek {positionMs}
class MediaControls {
 public:
  MediaControls(flutter::BinaryMessenger* messenger, HWND window);
  ~MediaControls();

  // Zpráva okna, ve které SMTC (z cizího vlákna) předává stisknutá tlačítka.
  static constexpr UINT kButtonMessage = WM_APP + 0x4D43;
  static constexpr UINT kSeekMessage = WM_APP + 0x4D44;

  // Zavolá se na hlavním vlákně z obsluhy zpráv okna.
  void OnButtonMessage(WPARAM button);
  void OnSeekMessage(LPARAM position_ms);

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_MEDIA_CONTROLS_H_
