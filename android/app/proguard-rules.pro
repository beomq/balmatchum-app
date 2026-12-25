# Flutter's Gradle plugin adds this file to every release build by itself.
#
# google_mobile_ads brings WorkManager 2.7.0 and Room 2.2.5. Both make classes by name, and their own rules
# keep only the class. Since Android Gradle Plugin 9, R8 removes a constructor that no rule names: the app
# then ends at the start, and work that WorkManager runs once fails.
# WorkManager 2.11.2 and Room 2.7.0 carry the same two rules. Remove these once the ads need such versions.
-keepclassmembers class * extends androidx.room.RoomDatabase { void <init>(); }
-keepclassmembers class * extends androidx.work.InputMerger { void <init>(); }
