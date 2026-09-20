#!/usr/bin/env python3
"""
FitCheck Secure Desktop Launcher

Prompts for runtime credentials with terminal echo disabled, keeps keys
in-memory only, and passes them directly to the prebuilt desktop app child process.
Keys are NEVER passed to Gradle, written to files, logged, or retained.
"""

import sys
import os
import getpass
import subprocess
import signal

def find_java():
    candidates = [
        os.environ.get("JAVA_HOME", ""),
        "/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home",
        "/opt/homebrew/opt/openjdk/libexec/openjdk.jdk/Contents/Home",
        "/Applications/IntelliJ IDEA.app/Contents/jbr/Contents/Home"
    ]
    for c in candidates:
        if c and os.path.isdir(c):
            bin_java = os.path.join(c, "bin", "java")
            if os.path.isfile(bin_java) and os.access(bin_java, os.X_OK):
                return c, bin_java
    # Fallback to system java
    return "", "java"

def main():
    repo_root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    jar_path = os.path.join(repo_root, "desktop", "build", "compose", "jars", "desktop-macos-arm64-1.0.0.jar")
    java_home, java_bin = find_java()

    print("=" * 60)
    print(" FitCheck — Secure Desktop Launcher")
    print("=" * 60)
    print("All keys entered here stay in memory and are passed solely to the")
    print("desktop application child process. Keys are never logged or stored.\n")

    # Ensure application jar is built before collecting credentials
    if not os.path.isfile(jar_path):
        print("Pre-building desktop application jar (no secrets involved)...")
        gradle_env = os.environ.copy()
        if java_home:
            gradle_env["JAVA_HOME"] = java_home
        res = subprocess.run(
            ["./gradlew", ":desktop:packageUberJarForCurrentOS", "--console=plain"],
            cwd=repo_root, env=gradle_env
        )
        if res.returncode != 0 or not os.path.isfile(jar_path):
            print("\nError: Failed to build desktop application jar.", file=sys.stderr)
            sys.exit(1)
        print("Desktop application built successfully.\n")

    # Non-secret provider / model selection
    default_provider = "openai"
    provider_input = input(f"Enter LLM provider [openai / anthropic / fixture] (default: {default_provider}): ").strip().lower()
    provider = provider_input if provider_input else default_provider

    model = ""
    llm_key = ""
    tavily_key = ""

    if provider == "fixture":
        print("\nMode: Offline fixture mode. No API keys required.")
    else:
        default_model = "gpt-4o" if provider == "openai" else "claude-3-5-sonnet-20241022"
        model_input = input(f"Enter model ID (default: {default_model}): ").strip()
        model = model_input if model_input else default_model

        try:
            llm_key = getpass.getpass("\nEnter Application LLM Key (hidden): ").strip()
        except (KeyboardInterrupt, EOFError):
            print("\nCancelled.")
            sys.exit(130)

        if not llm_key:
            print("\nError: Application LLM key cannot be empty for live provider mode.", file=sys.stderr)
            sys.exit(1)

        try:
            tavily_key = getpass.getpass("Enter Tavily Search Key (hidden, press Enter to skip): ").strip()
        except (KeyboardInterrupt, EOFError):
            print("\nCancelled.")
            sys.exit(130)

        if not tavily_key:
            print("Notice: Tavily key skipped. Live retailer search across Amazon/Noon/Temu will be unavailable.")

    # Prepare child environment with in-memory secrets
    child_env = os.environ.copy()
    child_env["FITCHECK_PROVIDER"] = provider
    child_env["FITCHECK_MODEL"] = model
    if llm_key:
        child_env["FITCHECK_LLM_KEY"] = llm_key
    if tavily_key:
        child_env["FITCHECK_TAVILY_KEY"] = tavily_key

    # Immediately delete references from Python scope
    del llm_key
    del tavily_key

    print("\nLaunching desktop application...")
    try:
        proc = subprocess.run(
            [java_bin, "--enable-native-access=ALL-UNNAMED", "-jar", jar_path],
            cwd=repo_root,
            env=child_env
        )
        sys.exit(proc.returncode)
    except KeyboardInterrupt:
        print("\nApplication closed.")
        sys.exit(0)
    finally:
        child_env.clear()

if __name__ == "__main__":
    main()
