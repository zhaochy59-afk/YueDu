package ohos_app_cangjie_entry

import kit.PerformanceAnalysisKit.Hilog
import kit.AbilityKit.Want
import kit.AbilityKit.UIAbility
import kit.AbilityKit.LaunchParam
import kit.AbilityKit.LaunchReason
import kit.ArkUI.WindowStage
import ohos.ark_interop.*
import ohos.ark_interop_helper.*

class MainAbility <: UIAbility {

    static var pickerHost: Option<MainAbility> = None

    static var pickerRuntime: Option<JSRuntime> = None

    static func getPickerRuntime(): JSRuntime {
        match (pickerRuntime) {
            case Some(v) => v
            case None =>
                let v = JSRuntime()
                pickerRuntime = Some(v)
                v
        }
    }


    public init() {
        super()
        registerSelf()
    }

    public override func onCreate(want: Want, launchParam: LaunchParam): Unit {
        MainAbility.pickerHost = Some(this)

        ReaderSettingsStorage.filePath =
            this.context.filesDir + "/reader_settings.json"

        ReaderDiskCache.baseDir = this.context.filesDir
        Hilog.info(1, "Cangjie", "MainAbility OnCreated.${want.abilityName}")
        match (launchParam.launchReason) {
            case LaunchReason.StartAbility => Hilog.info(1, "Cangjie", "START_ABILITY")
            case _ => ()
        }
    }

    public override func onWindowStageCreate(windowStage: WindowStage): Unit {
        Hilog.info(1, "Cangjie", "MainAbility onWindowStageCreate.")
        windowStage.loadContent("EntryView")
    }
}
