// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// The two pickers of the video feature. Each lets the user choose one
/// video, needs no permission, and brings it into the folder Dart names (the
/// clip's work folder). Backing out of a picker replies null; a full storage
/// fails with `no_space`.
///
/// `pickVideo`, "or choose from Files", is the iOS side of
/// ClipFilesChannel.kt: the document picker copies the file into the app
/// (and downloads it from iCloud first, with its own progress) before it
/// closes, and this moves that copy: a rename, so there is no copy progress
/// and `cancel` has nothing to stop.
///
/// `pickVideoFromPhotos` is the photo picker. It closes first, and only then
/// copies the video, or downloads it from iCloud: seconds to minutes, which
/// Dart has to know about (issue #160). `copyProgress` says so: once without
/// a fraction as soon as a video is chosen, then with one as the copy goes.
/// `cancel` stops it, and the pick fails with `cancelled`. A video that
/// Photos cannot hand over fails with `load_failed`.
final class ClipFilesChannel: NSObject, UIDocumentPickerDelegate,
  PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate
{
  private struct Pick {
    let id: Int?
    let dir: URL
    let result: FlutterResult
  }

  private struct Copying {
    let pick: Pick
    let progress: Progress
    let watch: NSKeyValueObservation

    /// What Dart was told last.
    var percent = 0
  }

  private let channel: FlutterMethodChannel
  private let worker = DispatchQueue(label: "cc.jami.simpleshottimer.clip_files")

  /// The pick whose picker is open.
  private var pending: Pick?

  /// The copy that Photos is making. Its pick is answered by whoever takes
  /// it from here: the end of the copy, or `cancel`.
  private var copying: Copying?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "cc.jami.simpleshottimer/clip_files", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "cancel":
      let id = (call.arguments as? [String: Any])?["pickId"] as? Int
      if let stopped = copying, stopped.pick.id == id {
        copying = nil
        stopped.progress.cancel()
        stopped.pick.result(FlutterError(code: "cancelled", message: nil, details: nil))
      }
      result(nil)
    case "pickVideo", "pickVideoFromPhotos":
      guard let dir = (call.arguments as? [String: Any])?["targetDir"] as? String else {
        return result(FlutterError(code: "copy_failed", message: "missing targetDir", details: nil))
      }
      if pending != nil { return result(FlutterError(code: "busy", message: nil, details: nil)) }
      guard let presenter = Self.topViewController() else {
        return result(FlutterError(code: "no_picker", message: "no window", details: nil))
      }
      let picker = call.method == "pickVideo" ? documentPicker() : photoPicker()
      // Swiping the picker away is backing out too.
      picker.presentationController?.delegate = self
      pending = Pick(
        id: (call.arguments as? [String: Any])?["pickId"] as? Int,
        dir: URL(fileURLWithPath: dir, isDirectory: true),
        result: result)
      presenter.present(picker, animated: true)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func documentPicker() -> UIViewController {
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.movie], asCopy: true)
    picker.delegate = self
    picker.allowsMultipleSelection = false
    return picker
  }

  private func photoPicker() -> UIViewController {
    var configuration = PHPickerConfiguration()
    configuration.filter = .videos
    // The video as it is stored. The default converts an HEVC or HDR one.
    configuration.preferredAssetRepresentationMode = .current
    let picker = PHPickerViewController(configuration: configuration)
    picker.delegate = self
    return picker
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let pick = pending else { return }
    guard let video = results.first?.itemProvider else { return backedOut() }
    pending = nil
    copyFromPhotos(video, for: pick)
  }

  private func copyFromPhotos(_ video: NSItemProvider, for pick: Pick) {
    report(nil)
    let type =
      video.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .movie) ?? false }
      ?? UTType.movie.identifier
    let progress = video.loadFileRepresentation(forTypeIdentifier: type) { [weak self] url, error in
      // Moved right here, off the main thread already: Photos deletes its
      // copy as soon as this returns.
      let reply: Any
      if let url = url {
        do {
          reply = try Self.move(url, into: pick.dir)
        } catch {
          reply = Self.failure(error)
        }
      } else {
        // Most often a video in iCloud, and no connection: nothing is wrong
        // with the file, so this is not `copy_failed`.
        reply = Self.failure(error ?? CocoaError(.fileReadUnknown), code: "load_failed")
      }
      DispatchQueue.main.async {
        // Cancelled, it is answered already. Photos then reports the end of
        // the copy late, or a second time.
        guard let self = self, self.copying?.pick.id == pick.id else { return }
        self.copying = nil
        pick.result(reply)
      }
    }
    let watch = progress.observe(\.fractionCompleted) { [weak self] progress, _ in
      let fraction = progress.fractionCompleted
      DispatchQueue.main.async {
        // By whole percent only, and nothing once the copy is over.
        let percent = Int(fraction * 100)
        guard let self = self, let copying = self.copying, copying.pick.id == pick.id,
          percent > copying.percent
        else { return }
        self.copying?.percent = percent
        self.report(fraction)
      }
    }
    copying = Copying(pick: pick, progress: progress, watch: watch)
  }

  private func report(_ fraction: Double?) {
    channel.invokeMethod("copyProgress", arguments: ["fraction": fraction as Any? ?? NSNull()])
  }

  nonisolated private static func failure(
    _ error: Error, code: String = "copy_failed"
  ) -> FlutterError {
    FlutterError(
      code: isNoSpace(error) ? "no_space" : code, message: "\(error)", details: nil)
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    guard let pick = pending else { return }
    pending = nil
    guard let picked = urls.first else { return pick.result(nil) }
    worker.async {
      do {
        let path = try Self.move(picked, into: pick.dir)
        DispatchQueue.main.async { pick.result(path) }
      } catch {
        DispatchQueue.main.async { pick.result(Self.failure(error)) }
      }
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    backedOut()
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    backedOut()
  }

  private func backedOut() {
    pending?.result(nil)
    pending = nil
  }

  /// Moves the picker's copy into [dir] under a plain file name; also when
  /// that fails, the picker's copy is gone afterwards. Not for the main
  /// thread.
  nonisolated private static func move(_ picked: URL, into dir: URL) throws -> String {
    let name = picked.lastPathComponent.replacingOccurrences(
      of: "[^A-Za-z0-9._-]", with: "_", options: .regularExpression)
    let target = dir.appendingPathComponent(name.isEmpty ? "clip.mov" : name)
    let files = FileManager.default
    try? files.removeItem(at: target)
    do {
      try files.moveItem(at: picked, to: target)
    } catch {
      defer { try? files.removeItem(at: picked) }
      try files.copyItem(at: picked, to: target)
    }
    return target.path
  }

  private static func topViewController() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }
}
