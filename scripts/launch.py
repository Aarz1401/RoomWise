#!/usr/bin/env python3
"""
RoomWise Desktop Launcher

Loads the tracked hackathon demo credentials from config.local.properties when
present, otherwise prompts with terminal echo disabled. Keys are never passed
to Gradle or printed by this launcher.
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
    print(" RoomWise — Secure Desktop Launcher")
    print("=" * 60)
    print("Credentials are loaded from config.local.properties when present,")
    print("then passed only to the desktop child process and never printed.\n")

    # Always ensure application jar is up-to-date before collecting credentials
    print("Verifying / building desktop application jar (incremental, no secrets)...")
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
    print("Desktop application is up to date.\n")

    # Read external local properties (never packaged into JAR)
    local_secrets = {}
    config_path = os.path.join(repo_root, "config.local.properties")
    if os.path.isfile(config_path):
        try:
            with open(config_path, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if not line or line.startswith("#"):
                        continue
                    if "=" in line:
                        k, v = line.split("=", 1)
                        k, v = k.strip(), v.strip()
                        if (v.startswith('"') and v.endswith('"')) or (v.startswith("'") and v.endswith("'")):
                            v = v[1:-1].strip()
                        if v:
                            local_secrets[k] = v
        except Exception:
            pass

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

        # Environment overrides win over config.local.properties
        env_llm = os.environ.get("FITCHECK_LLM_KEY") or os.environ.get("OPENAI_API_KEY") or os.environ.get("ANTHROPIC_API_KEY")
        config_llm = local_secrets.get("OPENAI_API_KEY") if provider == "openai" else local_secrets.get("ANTHROPIC_API_KEY")
        llm_key = env_llm or config_llm or ""

        if llm_key:
            source = "environment" if env_llm else "config.local.properties"
            print(f"\nApplication LLM Key loaded from {source}.")
        else:
            try:
                llm_key = getpass.getpass("\nEnter Application LLM Key (hidden): ").strip()
            except (KeyboardInterrupt, EOFError):
                print("\nCancelled.")
                sys.exit(130)

        if not llm_key:
            print("\nError: Application LLM key cannot be empty for live provider mode.", file=sys.stderr)
            sys.exit(1)

        env_tavily = os.environ.get("FITCHECK_TAVILY_KEY") or os.environ.get("TAVILY_API_KEY")
        config_tavily = local_secrets.get("TAVILY_API_KEY")
        tavily_key = env_tavily or config_tavily or ""

        if tavily_key:
            source = "environment" if env_tavily else "config.local.properties"
            print(f"Tavily Search Key loaded from {source}.")
        else:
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
