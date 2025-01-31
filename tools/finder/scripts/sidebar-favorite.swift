// Checks or adds a folder in the Finder sidebar Favorites.
//   swift sidebar-favorite.swift has <path>   exits 0 when the folder is already a favorite
//   swift sidebar-favorite.swift add <path>   appends the folder to the favorites
// Uses LSSharedFileList: deprecated, but still the only API that edits the sidebar.
import CoreServices
import Foundation

let args = CommandLine.arguments
guard args.count == 3, ["has", "add"].contains(args[1]) else {
  FileHandle.standardError.write("usage: sidebar-favorite.swift has|add <path>\n".data(using: .utf8)!)
  exit(2)
}
let target = URL(fileURLWithPath: (args[2] as NSString).expandingTildeInPath).standardizedFileURL

guard let list = LSSharedFileListCreate(nil, kLSSharedFileListFavoriteItems.takeUnretainedValue(), nil)?.takeRetainedValue() else {
  exit(1)
}

func favorites() -> [LSSharedFileListItem] {
  LSSharedFileListCopySnapshot(list, nil)?.takeRetainedValue() as? [LSSharedFileListItem] ?? []
}

func isFavorite() -> Bool {
  favorites().contains { item in
    guard let url = LSSharedFileListItemCopyResolvedURL(item, 0, nil)?.takeRetainedValue() as URL? else { return false }
    return url.standardizedFileURL.path == target.path
  }
}

if args[1] == "has" {
  exit(isFavorite() ? 0 : 1)
}

// kLSSharedFileListItemLast is a sentinel pointer, not a real object: Swift retains
// it and crashes, so insert after the current last favorite instead.
if !isFavorite() {
  guard let last = favorites().last else {
    FileHandle.standardError.write("the sidebar favorites list is empty\n".data(using: .utf8)!)
    exit(1)
  }
  LSSharedFileListInsertItemURL(list, last, nil, nil, target as CFURL, nil, nil)
}
exit(isFavorite() ? 0 : 1)
