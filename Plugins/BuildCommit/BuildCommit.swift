import Foundation
import PackagePlugin

/// Writes the commit a build is made from into the app, before every build.
///
/// `Context.gitInformation` in Package.swift looks simpler, but SwiftPM caches the
/// evaluated manifest and would keep naming an old commit.
@main
struct BuildCommit: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) -> [Command] {
        let package = context.package.directoryURL
        let output = context.pluginWorkDirectoryURL.appending(path: "Generated", directoryHint: .isDirectory)
        return [
            .prebuildCommand(
                displayName: "Build commit",
                executable: URL(filePath: "/bin/sh"),
                arguments: [package.appending(path: "scripts/write-build-commit.sh").path, package.path, output.path],
                outputFilesDirectory: output)
        ]
    }
}
