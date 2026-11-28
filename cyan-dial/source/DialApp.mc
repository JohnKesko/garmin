import Toybox.Application;
import Toybox.WatchUi;

// Starting point of the watch face
class DialApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        return [new DialView()];
    }
}
