import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class RunCoachApp extends Application.AppBase {

    private var _field as RunCoachField?;

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        _field = new RunCoachField();
        return [ _field ];
    }

    function onSettingsChanged() as Void {
        if (_field != null) {
            _field.loadSettings();
        }
        WatchUi.requestUpdate();
    }
}
