import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class FaceApp extends Application.AppBase {

    private var _view as FaceView?;

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        _view = new FaceView();
        return [_view];
    }

    function onSettingsChanged() as Void {
        if (_view != null) {
            _view.loadSettings();
        }
        WatchUi.requestUpdate();
    }
}
