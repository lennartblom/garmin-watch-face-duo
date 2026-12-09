import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class FaceApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        var view = new FaceView();
        if (WatchUi has :WatchFaceDelegate) {
            return [view, new FaceDelegate(view)];
        }
        return [view];
    }
}
