# JeKa vs Maven vs Gradle: building Commons Lang 3

The same clean build of [Apache Commons Lang](https://github.com/apache/commons-lang) 3.22.0 (compile and run the
tests), with JeKa, Maven and Gradle, recorded side by side in real time.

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
Gradle daemon), with no build cache. The three run the test classes in parallel forked JVMs.

## Same work for the three

The repository holds the sources of the `rel/commons-lang-3.22.0` tag, with three builds. To keep the race short, 4 test
classes are removed:

- `FastDateParserTest` and `FastDateParser_TimeZoneStrategyTest`, the two slowest (about 2 minutes of the 2.5 minutes
  of test time), with `FastDateParserJava15BugTest`, which uses `FastDateParserTest`.
- `ExtendedMessageFormatTest`, whose tests load the formats of every locale of the JDK (about 9 s).

So are the slowest test methods left: `testFourYears` of `DurationFormatUtilsTest`, `testGetClassLongName` of
`ClassUtilsOssFuzzTest` and `testStartTimer` of `TimedSemaphoreTest`.

| Tool   | Build files                                                  |
|--------|--------------------------------------------------------------|
| JeKa   | `jeka.properties`, `jeka.project.deps`, `jeka`, `jeka.ps1`   |
| Maven  | `pom.xml`, `mvnw`, `mvnw.cmd`, `.mvn/wrapper/`               |
| Gradle | `build.gradle`, `settings.gradle`, `gradlew`, `gradlew.bat`, `gradle/wrapper/` |

Each build does only what the three have in common:

- **Compilation**: the 265 main and 368 test sources, by the JDK 25 for Java 8 (`--release 8`), UTF-8,
  `-proc:none`. JeKa also turns off javac's warnings and notes (`-nowarn -XDsuppressNotes`).
- **Tests**: the same 24,945 tests of the same 321 classes, run by JUnit 5.14.4 on Java 25 with the JVM options
  of Commons Lang's pom. The three test classpaths hold the same 23 jars, in the same versions.
  - Test classes: Maven and Gradle pick them from their file names, with Surefire's default patterns
    (top-level classes named `Test*`, `*Test`, `*Tests` or `*TestCase`; `exclude '**/*$*'` in `build.gradle`).
    JeKa uses its default: no name pattern, JUnit runs every class it recognizes as a test, which gives the same
    321 classes. JUnit also reports, without running them, two anonymous subclasses of `ClassUtilsTest`.
  - Maven: half the cores (`<forkCount>0.5C</forkCount>`).
  - JeKa: up to half the cores (`@project.test.forkCount=auto`): the fewest forks that run the tests about as fast as
    more would, from the test durations of the previous run, the warm-up one.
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
