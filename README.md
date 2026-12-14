# JeKa vs Maven vs Gradle: building Commons Lang 3

The same clean build of [Apache Commons Lang](https://github.com/apache/commons-lang) 3.22.0 (compile and run the
tests), with JeKa, Maven and Gradle, recorded side by side in real time.

> [!NOTE]
> **Status: not recorded yet.** The JeKa build needs a JeKa release newer than 0.11.80, which fails to read a POM
> on this test classpath (objenesis-parent 3.4, fixed on JeKa's master). The recording follows that release.

![JeKa, Maven and Gradle building Commons Lang 3](race/race.gif)

Also as a video: [race/race.mp4](race/race.mp4).

See [race/versions.txt](race/versions.txt) for the machine, JDK and tool versions of this recording.

## The commands

| Tool   | Command                                   |
|--------|-------------------------------------------|
| JeKa   | `./jeka project: test --clean --duration` |
| Maven  | `./mvnw clean test`                       |
| Gradle | `./gradlew clean test`                    |

The three tools run on the same JDK (25), after a first run that downloaded the dependencies (and started the
Gradle daemon), with no build cache. JeKa and Gradle run the test classes in parallel forked JVMs, Maven in one
(Surefire's default).

## Same work for the three

The repository holds the sources of the `rel/commons-lang-3.22.0` tag, with three builds:

| Tool   | Build files                                                  |
|--------|--------------------------------------------------------------|
| JeKa   | `jeka.properties`, `jeka.project.deps`, `jeka`, `jeka.ps1`   |
| Maven  | `pom.xml`, `mvnw`, `mvnw.cmd`, `.mvn/wrapper/`               |
| Gradle | `build.gradle`, `settings.gradle`, `gradlew`, `gradlew.bat`, `gradle/wrapper/` |

Each build does only what the three have in common:

- **Compilation**: the 265 main and 372 test sources, for Java 8. Maven and Gradle compile with the JDK 25
  (`--release 8`, UTF-8, `-proc:none`); JeKa compiles with a JDK 8 (`@project.javaVersion=8`), with javac's
  warnings and notes turned off (`-nowarn -XDsuppressNotes`).
- **Tests**: the same 108,482 tests of the same 325 classes, picked with Surefire's default name patterns, run by
  JUnit 5.14.4 on Java 25 with the JVM options of Commons Lang's pom. The three test classpaths hold the
  same 23 jars, in the same versions.
  - Maven: one forked JVM (Surefire's default).
  - JeKa: several forked JVMs, up to half the cores, balanced from the test durations of the previous run
    (`@project.test.forkCount=auto`).
  - Gradle: half the cores (`maxParallelForks`), the upper limit of JeKa's automatic fork count.

Commons Lang's own pom inherits `commons-parent`, whose build also runs RAT, the enforcer, JaCoCo, the OSGi
bundle plugin, javadoc, the sources and test jars, two SBOM generators and moditect. These are for the Apache release,
and only Maven would run them, so `pom.xml` is a minimal one, with the dependencies, compiler options and test JVM
options of the [original](https://github.com/apache/commons-lang/blob/rel/commons-lang-3.22.0/pom.xml).
The Gradle build follows the shape of Gradle's own
[conversion of Commons Lang](https://github.com/gradle/performance-comparisons/tree/commons-lang), updated to JUnit 5.

## Record it again

On a quiet machine (other running processes skew the race), with a JDK 25 in `JAVA_HOME` and
[asciinema](https://asciinema.org), [agg](https://github.com/asciinema/agg), ImageMagick 7 and ffmpeg (with
`drawtext`) installed:

```shell
race/record.sh
```

It runs each build once to warm up, then records each build alone, in a terminal of the same size, so that the three
don't compete for the CPU. The three recordings are put side by side, all starting at 0, with no speed-up: each one
ends when its build ends, and shows its duration. It writes `race/race.mp4` and `race/race.gif` (both 10 frames per
second) and `race/versions.txt`.

## License

Commons Lang is licensed under the Apache License 2.0 (see `LICENSE.txt` and `NOTICE.txt`). The build files and
scripts added here are under the same license.
