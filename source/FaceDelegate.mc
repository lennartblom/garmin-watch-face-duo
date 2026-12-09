import Toybox.Application.WatchFaceConfig;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Press and hold on the glyph opens Garmin's own view for what it shows:
// floors on the stairs, steps on the upper ring, battery on the dots.
// (Watch faces only get press-and-hold, not a plain tap.)
class FaceDelegate extends WatchUi.WatchFaceDelegate {

    private var _view as FaceView;

    function initialize(view as FaceView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    // The style was changed in the watch face editor.
    function onWatchFaceConfigEdited(options as { :configId as WatchFaceConfig.Id, :type as WatchUi.WatchFaceConfigType or Null, :committed as Boolean }) as Void {
        _view.loadSettings(options[:configId] as WatchFaceConfig.Id?);
        WatchUi.requestUpdate();
    }

    function onPress(clickEvent as WatchUi.ClickEvent) as Boolean {
        var xy = clickEvent.getCoordinates();
        var type = _view.complicationAt(xy[0], xy[1]);
        if (type == null) {
            return false;
        }
        try {
            Complications.exitTo(new Complications.Id(type));
            return true;
        } catch (e) {
            System.println("No app for complication " + type);
        }
        return false;
    }
}
