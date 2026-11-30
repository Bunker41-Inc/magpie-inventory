# Hotwire Native, ML Kit, CameraX, OkHttp, WorkManager and kotlinx.serialization ship their
# own consumer rules. App-specific rules:

# Hotwire reads @HotwireDestinationDeepLink from registered fragment destinations by reflection
# and instantiates them by class name.
-keepattributes RuntimeVisibleAnnotations
-keep class com.example.magpie.web.MagpieWebFragment { *; }

# WorkManager instantiates workers reflectively by class name.
-keep class com.example.magpie.offline.ReplayWorker { <init>(...); }
