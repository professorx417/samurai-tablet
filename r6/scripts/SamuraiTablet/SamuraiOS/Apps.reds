// SamuraiOS apps. Adding an app = write its class + one line in SamuraiOSApps.All().

module SamuraiOS.Apps
import SamuraiOS.Core.*
import SamuraiOS.Radio.*      // the Radio app lives in Radio.reds
import SamuraiOS.Vehicles.*   // the Vehicles app lives in Vehicles.reds
import SamuraiOS.Phone.*      // the Phone app lives in Phone.reds
import SamuraiOS.Call.*       // the call view lives in Call.reds
import SamuraiOS.Messages.*   // the Messages app lives in Messages.reds
import SamuraiOS.Minimap.*    // the Map app lives in Minimap.reds
import SamuraiOS.Email.*      // the Email app lives in Email.reds
import SamuraiOS.TV.*         // the TV app lives in TV.reds
import SamuraiOS.Net.*        // the NET app lives in Net.reds
import SamuraiOS.Settings.*   // the Settings app lives in Settings.reds
import SamuraiOS.Journal.*    // the Journal app lives in Journal.reds

public abstract class SamuraiOSApps extends IScriptable {
  // The home screen shows these, in this order, grouped by use (2026-12-02): people
  // (Phone, Messages, Email), then the Journal (since 2026-12-16: the jobs you are on and the
  // shards you carry; before the Map at the user's request, so the top row ends with JOURNAL and
  // MAP, and VEHICLES starts the second), getting around (Map, Vehicles), listening, watching and
  // browsing (Radio, TV, NET), then Settings last.
  public static func All() -> array<ref<SamuraiOSApp>> {
    let apps: array<ref<SamuraiOSApp>>;
    ArrayPush(apps, new SamuraiOSPhoneApp());
    ArrayPush(apps, new SamuraiOSMessagesApp());
    ArrayPush(apps, new SamuraiOSEmailApp());
    ArrayPush(apps, new SamuraiOSJournalApp());
    ArrayPush(apps, new SamuraiOSMinimapApp());
    ArrayPush(apps, new SamuraiOSVehiclesApp());
    ArrayPush(apps, new SamuraiOSRadioApp());
    ArrayPush(apps, new SamuraiOSTVApp());
    ArrayPush(apps, new SamuraiOSNetApp());
    ArrayPush(apps, new SamuraiOSSettingsApp());
    return apps;
  }

  // Apps with no home tile, opened by other means (the call view opens itself
  // when a call starts).
  public static func Hidden() -> array<ref<SamuraiOSApp>> {
    let apps: array<ref<SamuraiOSApp>>;
    ArrayPush(apps, new SamuraiOSCallApp());
    return apps;
  }
}
