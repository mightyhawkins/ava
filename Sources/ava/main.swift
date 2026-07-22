import AvaCore
import Foundation

// CLI entry point. Subcommands (setup, status, doctor, search, reindex, quality,
// serve, uninstall) are implemented from Phase 3 onward — see contracts/cli.md.

let usage = """
    ava \(AvaCore.version) — local semantic retrieval over an Obsidian vault

    usage: ava <command>

      setup       configure the vault and install the indexing agent
      status      report health
      doctor      diagnose configuration and runtime problems
      search      query the index
      reindex     reconcile or fully rebuild the index
      quality     report content-quality problems found in the vault
      serve       run the MCP stdio server (invoked by Claude Code)
      uninstall   remove the agent, index and configuration

    No command is implemented yet — Phase 1 scaffolding only.
    """

FileHandle.standardError.write(Data(usage.utf8))
exit(2)
