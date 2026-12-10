# WorkManager creates its Room database by reflection. Keep the generated
# classes so R8 doesn't strip them in release builds (startup crash:
# "Failed to create an instance of class androidx.work.impl.WorkDatabase").
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.impl.** { *; }
-dontwarn androidx.work.**
