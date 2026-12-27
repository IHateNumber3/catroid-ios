import Foundation

/// Formula keys from Android XStream archives that are not yet native BrickField cases.
public struct AndroidBrickFormulaField: Hashable {
    public let rawValue: String
    public init(_ rawValue: String) { self.rawValue = rawValue }
}

/// Shared model for Android brick types whose action implementation is provided by
/// ActionFactory. It retains the exact Android type and every formula category.
open class AndroidCompatibleBrick: UserVariableBrickWithFormula {
    /// External hardware and laser operations remain visible as Android-compatible UI
    /// prototypes, but are deliberately non-executable in this teen build.
    public static func isRestrictedHardwareType(_ type: String) -> Bool {
        let restricted: Set<String> = [
            "ArduinoSendPWMValueBrick", "ArduinoSendDigitalValueBrick",
            "LegoEv3MotorMoveBrick", "LegoEv3MotorStopBrick", "LegoEv3SetLedBrick",
            "LegoEv3MotorTurnAngleBrick", "LegoEv3PlayToneBrick",
            "LegoNxtMotorMoveBrick", "LegoNxtMotorStopBrick", "LegoNxtMotorTurnAngleBrick",
            "LegoNxtPlayToneBrick",
            "PhiroMotorMoveBackwardBrick", "PhiroMotorMoveForwardBrick", "PhiroMotorStopBrick",
            "PhiroPlayToneBrick", "PhiroRGBLightBrick", "PhiroIfLogicBeginBrick",
            "JumpingSumoAnimationsBrick", "JumpingSumoSoundBrick", "JumpingSumoJumpHighBrick",
            "JumpingSumoJumpLongBrick", "JumpingSumoMoveBackwardBrick", "JumpingSumoMoveForwardBrick",
            "JumpingSumoNoSoundBrick", "JumpingSumoRotateLeftBrick", "JumpingSumoRotateRightBrick",
            "JumpingSumoTakingPictureBrick", "JumpingSumoTurnBrick",
            "DroneEmergencyBrick", "DroneFlipBrick", "DroneMoveBackwardBrick", "DroneMoveDownBrick",
            "DroneMoveForwardBrick", "DroneMoveLeftBrick", "DroneMoveRightBrick", "DroneMoveUpBrick",
            "DronePlayLedAnimationBrick", "DroneSwitchCameraBrick", "DroneTakeOffLandBrick",
            "DroneTurnLeftBrick", "DroneTurnRightBrick",
            "RaspiPwmBrick", "RaspiSendDigitalValueBrick", "RaspiIfLogicBeginBrick",
            "WhenRaspiPinChangedBrick",
            "SaveLaserBrick", "ShareLaserBrick", "StartCutBrick", "StopCutBrick",
            "StartEngraveBrick", "StopEngraveBrick", "SetNfcTagBrick"
        ]
        return restricted.contains(type)
    }

    public private(set) var androidTypeName: String = ""
    public var selectedUserVariable: UserVariable? {
        get { userVariable }
        set { userVariable = newValue }
    }

    public var requiresVariableSelection: Bool {
        return ["AskBrick", "AskSpeechBrick", "HideTextBrick", "ShowTextColorSizeAlignmentBrick", "ReadVariableFromFileBrick", "WriteVariableToFileBrick", "WriteVariableOnDeviceBrick", "WebRequestBrick", "StartListeningBrick"].contains(androidTypeName)
    }
    public var defaultAndroidFormulaField: AnyHashable? { formulaMap.keys.first }
    public var displayTitle: String { AndroidCompatibleBrickMetadata.title(for: androidTypeName) }
    /// Formula order follows the matching Android brick layout/metadata declaration.
    public var androidFormulaFieldOrder: [String] {
        AndroidCompatibleBrickMetadata.fields(for: androidTypeName).map(\.rawValue)
    }

    public required init() { super.init() }

    public init(androidTypeName: String) {
        self.androidTypeName = androidTypeName
        super.init()
        for field in AndroidCompatibleBrickMetadata.fields(for: androidTypeName) {
            addAllowedBrickField(field)
        }
    }

    public func registerArchivedFormulaFields(_ list: CatrobatXMLNode?) {
        guard let list else { return }
        for formula in list.children where formula.name == "formula" {
            guard let raw = formula.attributes["category"], !raw.isEmpty else { continue }
            if let field = BrickField(rawValue: raw) {
                if !formulaMap.containsKey(field) { addAllowedBrickField(field) }
            } else {
                let field = AndroidBrickFormulaField(raw)
                if !formulaMap.containsKey(field) { addAllowedBrickField(AnyHashable(field)) }
            }
        }
    }

    public func formula(_ field: BrickField, _ fallback: Double = 0) -> Formula {
        return formulaWithBrickField(field) ?? Formula(fallback)
    }

    private func selectedOrCreateVariable(in sprite: Sprite, name: String = "Переменная") -> UserVariable {
        if let userVariable { return userVariable }
        let variable = sprite.userVariables.first ?? UserVariable(name: name)
        if !sprite.userVariables.contains(where: { $0 === variable }) { sprite.addUserVariable(variable) }
        userVariable = variable
        return variable
    }

    private func archivedText(_ key: String) -> String {
        return catrobatXMLArchive?[child: key]?.text
            ?? catrobatXMLArchive?[child: key]?.attributes["value"]
            ?? ""
    }

    /// Human-readable value retained from an Android Spinner selection.
    /// The fallback is used when an archive stores only an index or no selection.
    public func archivedDisplayValue(for key: String, fallback: String) -> String {
        let value = archivedText(key)
        return value.isEmpty ? fallback : value
    }

    private func archivedInt(_ key: String, _ fallback: Int) -> Int {
        return Int(archivedText(key)) ?? fallback
    }

    private func currentScene(for sprite: Sprite) -> Scene? {
        return ProjectManager.shared.currentProject?.sceneList.first {
            $0.spriteList.contains { $0 === sprite }
        }
    }

    private func otherSprite(in sprite: Sprite) -> Sprite? {
        return currentScene(for: sprite)?.spriteList.first { $0 !== sprite }
    }

    private func targetSceneName(_ sprite: Sprite) -> String? {
        let stored = archivedText("sceneName")
        if !stored.isEmpty { return stored }
        let current = currentScene(for: sprite)
        return ProjectManager.shared.currentProject?.sceneList.first { $0 !== current }?.name
    }

    open override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        if let other = other as? AndroidCompatibleBrick {
            androidTypeName = other.androidTypeName
            selectedUserVariable = other.selectedUserVariable
        }
    }

    open override func addRequiredResources(_ resourcesSet: ResourcesSet) {
        guard !Self.isRestrictedHardwareType(androidTypeName) else { return }
        switch androidTypeName {
        case "CameraBrick", "ChooseCameraBrick":
            resourcesSet.add(.cameraBack)
        case "FlashBrick":
            resourcesSet.add(.cameraFlash)
        case "AskSpeechBrick", "StartListeningBrick":
            resourcesSet.add(.speechRecognition)
            resourcesSet.add(.microphone)
        case "SetNfcTagBrick":
            resourcesSet.add(.nfcAdapter)
        case "WebRequestBrick", "OpenUrlBrick":
            resourcesSet.add(.networkConnection)
        case "ReadVariableFromFileBrick":
            resourcesSet.add(.storageRead)
        case "WriteVariableToFileBrick", "WriteEmbroideryToFileBrick", "SavePlotBrick", "SaveLaserBrick":
            resourcesSet.add(.storageWrite)
        case "ArduinoSendPWMValueBrick":
            resourcesSet.add(.bluetoothSensorsArduino)
        case "LegoEv3MotorMoveBrick", "LegoEv3MotorStopBrick", "LegoEv3SetLedBrick":
            resourcesSet.add(.bluetoothLegoEv3)
        case "LegoNxtMotorMoveBrick", "LegoNxtMotorStopBrick", "LegoNxtMotorTurnAngleBrick":
            resourcesSet.add(.bluetoothLegoNxt)
        case "PhiroMotorMoveBackwardBrick", "PhiroMotorMoveForwardBrick", "PhiroMotorStopBrick", "PhiroPlayToneBrick", "PhiroRGBLightBrick":
            resourcesSet.add(.bluetoothPhiro)
        default: break
        }
        super.addRequiredResources(resourcesSet)
    }

    public override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        guard !Self.isRestrictedHardwareType(androidTypeName) else { return }
        let factory = sprite.actionFactory
        switch androidTypeName {
        case "CameraBrick":
            sequence.addAction(factory.createUpdateCameraPreviewAction(true))
        case "ChooseCameraBrick":
            if archivedText("camera").lowercased().contains("front") {
                sequence.addAction(factory.createSetFrontCameraAction())
            } else {
                sequence.addAction(factory.createSetBackCameraAction())
            }
        case "ArcBrick":
            sequence.addAction(factory.createArcAction(sprite, sequence, .CLOCKWISE, formula(.arcRadius), formula(.degrees)))
        case "GoThroughBrick":
            sequence.addAction(factory.createGoThroughAction(sprite, sequence, formula(.goThroughX1), formula(.goThroughY1), formula(.goThroughX2), formula(.goThroughY2)))
        case "GoToBrick":
            if let target = otherSprite(in: sprite),
               let action = factory.createGoToAction(sprite, target, archivedInt("spinnerSelection", 82)) {
                sequence.addAction(action)
            }
        case "PointToBrick":
            if let target = otherSprite(in: sprite) { sequence.addAction(factory.createPointToAction(sprite, target)) }
        case "BackgroundRequestBrick", "LookRequestBrick":
            let field: BrickField = androidTypeName == "BackgroundRequestBrick" ? .backgroundRequest : .lookRequest
            sequence.addAction(factory.createLookRequestAction(sprite, sequence, formula(field)))
        case "ShowTextBrick":
            sequence.addAction(factory.createSetTextAction(sprite, sequence, formula(.xPosition), formula(.yPosition), formula(.showtext)))
        case "HideTextBrick":
            sequence.addAction(factory.createHideVariableAction(sprite, selectedOrCreateVariable(in: sprite), AndroidStringProvider()))
        case "ShowTextColorSizeAlignmentBrick":
            sequence.addAction(factory.createShowVariableColorAndSizeAction(sprite, sequence, formula(.xPosition), formula(.yPosition), formula(.size), formula(.color), selectedOrCreateVariable(in: sprite), archivedInt("alignment", 0), AndroidStringProvider()))
        case "SceneStartBrick", "SceneTransitionBrick":
            if let sceneName = targetSceneName(sprite) {
                let action = androidTypeName == "SceneStartBrick"
                    ? factory.createSceneStartAction(sceneName, sprite)
                    : factory.createSceneTransitionAction(sceneName, sprite)
                sequence.addAction(action)
            }
        case "PlaySoundAndWaitBrick":
            if let sound = sprite.soundList.first {
                sequence.addAction(factory.createPlaySoundAction(sprite, sound))
                sequence.addAction(factory.createWaitForSoundAction(sprite, sequence, Formula(0), sound.fileName ?? sound.name))
            }
        case "PlaySoundAtBrick":
            if let sound = sprite.soundList.first {
                sequence.addAction(factory.createPlaySoundAtAction(sprite, sequence, formula(.playSoundAt), sound))
            }
        case "StoreCSVIntoUserListBrick":
            let list = AddItemToUserListBrick.firstList(for: sprite)
            sequence.addAction(factory.createStoreCSVIntoUserListAction(sprite, sequence, formula(.storeCsvIntoUserlistColumn), formula(.storeCsvIntoUserlistCsv), list))
        case "AssertUserListsBrick":
            if sprite.userLists.count >= 2 {
                sequence.addAction(factory.createAssertUserListsAction(sprite, sequence, sprite.userLists[0], sprite.userLists[1], "0"))
            }
        case "WriteVariableOnDeviceBrick":
            sequence.addAction(factory.createWriteVariableOnDeviceAction(selectedOrCreateVariable(in: sprite)))
        case "SetInstrumentBrick":
            let value = Int(formula(.note).getRoot().rawValue ?? "0") ?? 0
            sequence.addAction(factory.createSetInstrumentAction(PickableMusicalInstrument(rawValue: value) ?? .piano))
        case "ArduinoSendPWMValueBrick":
            sequence.addAction(factory.createSendPWMArduinoValueAction(sprite, sequence, formula(.arduinoAnalogPinNumber), formula(.arduinoAnalogPinValue)))
        case "LegoEv3MotorMoveBrick":
            let motor = LegoEv3MotorMoveBrick.Motor(rawValue: archivedText("motor")) ?? .MOTOR_A
            sequence.addAction(factory.createLegoEv3SingleMotorMoveAction(sprite, sequence, motor, formula(.legoEv3Speed)))
        case "LegoEv3MotorStopBrick":
            let motor = LegoEv3MotorStopBrick.Motor(rawValue: archivedText("motor")) ?? .MOTOR_A
            sequence.addAction(factory.createLegoEv3MotorStopAction(motor))
        case "LegoEv3SetLedBrick":
            let status = LegoEv3SetLedBrick.LedStatus(rawValue: archivedText("ledStatus")) ?? .GREEN
            sequence.addAction(factory.createLegoEv3SetLedAction(status))
        case "LegoNxtMotorMoveBrick":
            let motor = LegoNxtMotorMoveBrick.Motor(rawValue: archivedText("motor")) ?? .MOTOR_A
            sequence.addAction(factory.createLegoNxtMotorMoveAction(sprite, sequence, motor, formula(.legoNxtSpeed)))
        case "LegoNxtMotorStopBrick":
            let motor = LegoNxtMotorStopBrick.Motor(rawValue: archivedText("motor")) ?? .MOTOR_A
            sequence.addAction(factory.createLegoNxtMotorStopAction(motor))
        case "LegoNxtMotorTurnAngleBrick":
            let motor = LegoNxtMotorTurnAngleBrick.Motor(rawValue: archivedText("motor")) ?? .MOTOR_A
            sequence.addAction(factory.createLegoNxtMotorTurnAngleAction(sprite, sequence, motor, formula(.legoNxtDegrees)))
        case "PhiroMotorMoveForwardBrick":
            let motor = PhiroMotorMoveForwardBrick.Motor(rawValue: archivedText("motor")) ?? .MOTOR_BOTH
            sequence.addAction(factory.createPhiroMotorMoveForwardActionAction(sprite, sequence, motor, formula(.phiroSpeed)))
        case "PhiroMotorMoveBackwardBrick":
            let motor = PhiroMotorMoveBackwardBrick.Motor(rawValue: archivedText("motor")) ?? .MOTOR_BOTH
            sequence.addAction(factory.createPhiroMotorMoveBackwardActionAction(sprite, sequence, motor, formula(.phiroSpeed)))
        case "PhiroMotorStopBrick":
            let motor = PhiroMotorStopBrick.Motor(rawValue: archivedText("motor")) ?? .MOTOR_BOTH
            sequence.addAction(factory.createPhiroMotorStopActionAction(motor))
        case "PhiroPlayToneBrick":
            let tone = PhiroPlayToneBrick.Tone(rawValue: archivedText("tone")) ?? .TONE_1
            sequence.addAction(factory.createPhiroPlayToneActionAction(sprite, sequence, tone, formula(.phiroDurationInSeconds)))
        case "PhiroRGBLightBrick":
            let eye = PhiroRGBLightBrick.Eye(rawValue: archivedText("eye")) ?? .BOTH
            sequence.addAction(factory.createPhiroRgbLedEyeActionAction(sprite, sequence, eye, formula(.phiroLightRed), formula(.phiroLightGreen), formula(.phiroLightBlue)))
        case "CopyLookBrick":
            sequence.addAction(factory.createCopyLookAction(sprite, sequence, formula(.lookCopy), SetNextLookAction()))
        case "EditLookBrick":
            sequence.addAction(factory.createEditLookAction(sprite, sequence, SetNextLookAction()))
        case "PaintNewLookBrick":
            sequence.addAction(factory.createPaintNewLookAction(sprite, sequence, formula(.lookNew), SetNextLookAction()))
        case "CloneBrick":
            sequence.addAction(factory.createCloneAction(sprite))
        case "DeleteLookBrick":
            sequence.addAction(factory.createDeleteLookAction(sprite))
        case "NextLookBrick":
            sequence.addAction(factory.createSetNextLookAction(sprite, sequence))
        case "PreviousLookBrick":
            sequence.addAction(factory.createSetPreviousLookAction(sprite, sequence))
        case "OpenUrlBrick":
            sequence.addAction(factory.createOpenUrlAction(sprite, sequence, formula(.openUrl)))
        case "SetGravityBrick":
            sequence.addAction(factory.createSetGravityAction(sprite, sequence, formula(.physicsGravityX), formula(.physicsGravityY)))
        case "SetVelocityBrick":
            sequence.addAction(factory.createSetVelocityAction(sprite, sequence, formula(.physicsVelocityX), formula(.physicsVelocityY)))
        case "SetCameraFocusPointBrick":
            sequence.addAction(factory.createSetCameraFocusPointAction(sprite, sequence, formula(.horizontalFlexibility), formula(.verticalFlexibility)))
        case "SetPenColorBrick":
            sequence.addAction(factory.createSetPenColorAction(sprite, sequence, formula(.penColorRed), formula(.penColorGreen), formula(.penColorBlue)))
        case "SetThreadColorBrick":
            sequence.addAction(factory.createSetThreadColorAction(sprite, sequence, formula(.threadColor)))
        case "SetParticleColorBrick":
            sequence.addAction(factory.createSetParticleColorAction(sprite, formula(.color), sequence))
        case "SetBackgroundByIndexBrick":
            sequence.addAction(factory.createSetBackgroundByIndexAction(sprite, sequence, formula(.backgroundIndex), false))
        case "SetBackgroundByIndexAndWaitBrick":
            sequence.addAction(factory.createSetBackgroundByIndexAction(sprite, sequence, formula(.backgroundWaitIndex), true))
        case "SetBackgroundBrick", "SetBackgroundAndWaitBrick":
            if let look = currentScene(for: sprite)?.backgroundSprite?.lookList.first {
                sequence.addAction(factory.createSetBackgroundAction(look, androidTypeName == "SetBackgroundAndWaitBrick"))
            }
        case "SetLookBrick":
            sequence.addAction(factory.createSetLookByIndexAction(sprite, sequence, formula(.lookIndex)))
        case "FadeParticleEffectBrick":
            sequence.addAction(factory.createFadeParticleEffectsAction(sprite, true))
        case "ParticleEffectAdditivityBrick":
            sequence.addAction(factory.createAdditiveParticleEffectsAction(sprite, true))
        case "FlashBrick":
            sequence.addAction(factory.createFlashAction(true))
        case "StopSoundBrick":
            if let sound = sprite.soundList.first { sequence.addAction(factory.createStopSoundAction(sprite, sound)) }
        case "StopScriptBrick":
            sequence.addAction(factory.createStopScriptAction(0, sequence.script, sprite))
        case "StopPlotBrick":
            sequence.addAction(factory.createStopPlotAction(sprite))
        case "StopCutBrick":
            sequence.addAction(factory.createStopCutAction(sprite))
        case "StopEngraveBrick":
            sequence.addAction(factory.createStopEngraveAction(sprite))
        case "StartPlotBrick":
            sequence.addAction(factory.createStartPlotAction(sprite))
        case "StartCutBrick":
            sequence.addAction(factory.createStartCutAction(sprite))
        case "StartEngraveBrick":
            sequence.addAction(factory.createStartEngraveAction(sprite))
        case "SavePlotBrick":
            sequence.addAction(factory.createSavePlotAction(sprite, sequence, formula(.writeFilename)))
        case "SaveLaserBrick":
            sequence.addAction(factory.createSaveLaserAction(sprite, sequence, formula(.writeFilename)))
        case "SharePlotBrick":
            sequence.addAction(factory.createSharePlotAction(sprite, sequence, formula(.writeFilename)))
        case "ShareLaserBrick":
            sequence.addAction(factory.createShareLaserAction(sprite, sequence, formula(.writeFilename)))
        case "WriteEmbroideryToFileBrick":
            sequence.addAction(factory.createWriteEmbroideryToFileAction(sprite, sequence, formula(.writeFilename)))
        case "ReadVariableFromFileBrick":
            sequence.addAction(factory.createReadVariableFromFileAction(sprite, sequence, formula(.readFilename), selectedOrCreateVariable(in: sprite), false))
        case "WriteVariableToFileBrick":
            sequence.addAction(factory.createWriteVariableToFileAction(sprite, sequence, formula(.writeFilename), selectedOrCreateVariable(in: sprite)))
        case "WebRequestBrick":
            sequence.addAction(factory.createWebRequestAction(sprite, sequence, formula(.webRequest), selectedOrCreateVariable(in: sprite)))
        case "TapAtBrick":
            sequence.addAction(factory.createTapAtAction(sprite, sequence, formula(.xPosition), formula(.yPosition)))
        case "TapForBrick":
            sequence.addAction(factory.createTapForAction(sprite, sequence, formula(.xPosition), formula(.yPosition), formula(.timeToWaitInSeconds)))
        case "TouchAndSlideBrick":
            sequence.addAction(factory.createTouchAndSlideAction(sprite, sequence, formula(.xPosition), formula(.yPosition), formula(.xPositionChange), formula(.yPositionChange), formula(.timeToWaitInSeconds)))
        case "AskBrick":
            sequence.addAction(factory.createAskAction(sprite, sequence, formula(.askQuestion), selectedOrCreateVariable(in: sprite, name: "Ответ")))
        case "AskSpeechBrick":
            sequence.addAction(factory.createAskSpeechAction(sprite, sequence, formula(.askSpeechQuestion), selectedOrCreateVariable(in: sprite, name: "Ответ")))
        case "PlayNoteForBeatsBrick":
            sequence.addAction(factory.createPlayNoteForBeatsAction(sprite, sequence, formula(.noteToPlay), formula(.beatsToPlayNote)))
        case "PlayDrumForBeatsBrick":
            let drumValue = Int(formula(.playDrum).getRoot().rawValue ?? "0") ?? 0
            sequence.addAction(factory.createPlayDrumForBeatsAction(sprite, sequence, formula(.beatsToPlayNote), PickableDrum(drumValue)))
        case "SayBubbleBrick":
            sequence.addAction(factory.createThinkSayBubbleAction(sprite, sequence, AndroidStringProvider(), formula(.speak), 0))
        case "SayForBubbleBrick":
            sequence.addAction(factory.createThinkSayForBubbleAction(sprite, sequence, AndroidStringProvider(), formula(.speak), 0))
            sequence.addAction(factory.createWaitForBubbleBrickAction(sprite, sequence, formula(.timeToWaitInSeconds)))
        case "SetListeningLanguageBrick":
            sequence.addAction(factory.createSetListeningLanguageAction(formula(.string).getRoot().rawValue ?? "en-US"))
        case "StartListeningBrick":
            sequence.addAction(factory.createStartListeningAction(selectedOrCreateVariable(in: sprite)))
        case "SetNfcTagBrick":
            sequence.addAction(factory.createSetNfcTagAction(sprite, sequence, formula(.nfcNdefMessage), 0))
        default:
            break
        }
    }
}

private enum AndroidCompatibleBrickMetadata {
    static func title(for type: String) -> String {
        let titles: [String: String] = [
            "ArduinoSendPWMValueBrick": "Arduino: PWM",
            "ArcBrick": "Дуга",
            "AskBrick": "Спросить",
            "AskSpeechBrick": "Спросить голосом",
            "AssertUserListsBrick": "Проверить списки",
            "BackgroundRequestBrick": "Загрузить фон",
            "CameraBrick": "Камера",
            "ChooseCameraBrick": "Выбрать камеру",
            "CloneBrick": "Создать клон",
            "BroadcastBrick": "Передать сообщение",
            "BroadcastWaitBrick": "Передать сообщение и ждать",
            "CopyLookBrick": "Копировать образ",
            "DeleteLookBrick": "Удалить образ",
            "EditLookBrick": "Изменить образ",
            "FadeParticleEffectBrick": "Затухание частиц",
            "FlashBrick": "Вспышка",
            "GlideToBrick": "Плыть к координатам",
            "ForItemInUserListBrick": "Цикл по элементам списка",
            "ForVariableFromToBrick": "Цикл по диапазону",
            "GoToBrick": "Перейти к объекту",
            "GoThroughBrick": "Пройти сквозь",
            "HideTextBrick": "Скрыть текст",
            "JumpingSumoAnimationsBrick": "Jumping Sumo: анимация",
            "JumpingSumoSoundBrick": "Jumping Sumo: звук",
            "LegoEv3MotorMoveBrick": "LEGO EV3: движение мотора",
            "LegoEv3MotorStopBrick": "LEGO EV3: остановить мотор",
            "LegoEv3SetLedBrick": "LEGO EV3: светодиод",
            "LegoNxtMotorMoveBrick": "LEGO NXT: движение мотора",
            "LegoNxtMotorStopBrick": "LEGO NXT: остановить мотор",
            "LegoNxtMotorTurnAngleBrick": "LEGO NXT: повернуть мотор",
            "LookRequestBrick": "Запросить образ",
            "NextLookBrick": "Следующий образ",
            "OpenUrlBrick": "Открыть ссылку",
            "PaintNewLookBrick": "Нарисовать новый образ",
            "ParameterizedBrick": "Параметризованный блок",
            "ParameterizedEndBrick": "Конец параметризованного блока",
            "ParticleEffectAdditivityBrick": "Аддитивность частиц",
            "PhiroMotorMoveBackwardBrick": "Phiro: назад",
            "PhiroMotorMoveForwardBrick": "Phiro: вперёд",
            "PhiroMotorStopBrick": "Phiro: остановить мотор",
            "PhiroPlayToneBrick": "Phiro: звук",
            "PhiroRGBLightBrick": "Phiro: RGB-подсветка",
            "PlaceAtBrick": "Переместить в точку",
            "PlayDrumForBeatsBrick": "Играть ударные",
            "PlayNoteForBeatsBrick": "Играть ноту",
            "PlaySoundAndWaitBrick": "Воспроизвести звук и ждать",
            "PlaySoundAtBrick": "Воспроизвести звук с задержкой",
            "PointToBrick": "Указать на объект",
            "PreviousLookBrick": "Предыдущий образ",
            "ReadVariableFromFileBrick": "Прочитать переменную из файла",
            "SaveLaserBrick": "Сохранить лазерный проект",
            "SavePlotBrick": "Сохранить построение",
            "ShareLaserBrick": "Поделиться лазерным проектом",
            "SharePlotBrick": "Поделиться построением",
            "SayBubbleBrick": "Показать речевое облако",
            "SayForBubbleBrick": "Показать облако на время",
            "SceneStartBrick": "Запустить сцену",
            "SceneTransitionBrick": "Переключить сцену",
            "SetBackgroundAndWaitBrick": "Установить фон и ждать",
            "SetBackgroundBrick": "Установить фон",
            "SetBackgroundByIndexAndWaitBrick": "Установить фон по номеру и ждать",
            "SetBackgroundByIndexBrick": "Установить фон по номеру",
            "SetCameraFocusPointBrick": "Точка фокусировки камеры",
            "SetGravityBrick": "Установить гравитацию",
            "SetInstrumentBrick": "Выбрать инструмент",
            "SetListeningLanguageBrick": "Язык распознавания",
            "SetLookBrick": "Установить образ",
            "SetNfcTagBrick": "Записать NFC-тег",
            "SetParticleColorBrick": "Цвет частиц",
            "SetPenColorBrick": "Цвет пера",
            "SetThreadColorBrick": "Цвет нити",
            "SetVelocityBrick": "Установить скорость",
            "ShowTextBrick": "Показать текст",
            "ShowTextColorSizeAlignmentBrick": "Текст: цвет, размер и выравнивание",
            "StartCutBrick": "Начать резку",
            "StartEngraveBrick": "Начать гравировку",
            "StartListeningBrick": "Начать распознавание речи",
            "StartPlotBrick": "Начать построение",
            "StopCutBrick": "Остановить резку",
            "StopEngraveBrick": "Остановить гравировку",
            "StopPlotBrick": "Остановить построение",
            "StopScriptBrick": "Остановить скрипт",
            "StopSoundBrick": "Остановить звук",
            "StoreCSVIntoUserListBrick": "Импортировать CSV в список",
            "TapAtBrick": "Нажать в точке",
            "TapForBrick": "Нажимать заданное время",
            "TouchAndSlideBrick": "Коснуться и провести",
            "WebRequestBrick": "Веб-запрос",
            "WriteEmbroideryToFileBrick": "Сохранить вышивку",
            "WriteVariableToFileBrick": "Записать переменную в файл"
        ]
        return titles[type] ?? type.replacingOccurrences(of: "Brick", with: "")
    }

    static func fields(for type: String) -> [BrickField] {
        switch type {
        case "AskBrick": return [.askQuestion]
        case "AskSpeechBrick": return [.askSpeechQuestion]
        case "BackgroundRequestBrick": return [.backgroundRequest]
        case "CopyLookBrick": return [.lookCopy]
        case "EditLookBrick": return [.lookNew]
        case "LookRequestBrick": return [.lookRequest]
        case "OpenUrlBrick": return [.openUrl]
        case "PaintNewLookBrick": return [.lookNew]
        case "ReadVariableFromFileBrick": return [.readFilename]
        case "WriteVariableToFileBrick": return [.writeFilename]
        case "WriteEmbroideryToFileBrick": return [.writeFilename]
        case "SaveLaserBrick": return [.writeFilename]
        case "SavePlotBrick": return [.writeFilename]
        case "ShareLaserBrick": return [.writeFilename]
        case "SharePlotBrick": return [.writeFilename]
        case "SetBackgroundByIndexBrick": return [.backgroundIndex]
        case "SetBackgroundByIndexAndWaitBrick": return [.backgroundWaitIndex]
        case "SetCameraFocusPointBrick": return [.horizontalFlexibility, .verticalFlexibility]
        case "GlideToBrick": return [.durationInSeconds, .xDestination, .yDestination]
        case "PlaceAtBrick": return [.xPosition, .yPosition]
        case "SetGravityBrick": return [.physicsGravityX, .physicsGravityY]
        case "SetVelocityBrick": return [.physicsVelocityX, .physicsVelocityY]
        case "SetNfcTagBrick": return [.nfcNdefMessage]
        case "SetParticleColorBrick": return [.color]
        case "SetPenColorBrick": return [.penColorRed, .penColorGreen, .penColorBlue]
        case "SetThreadColorBrick": return [.threadColor]
        case "PlayNoteForBeatsBrick": return [.noteToPlay, .beatsToPlayNote]
        case "PlaySoundAtBrick": return [.playSoundAt]
        case "SetInstrumentBrick": return [.note]
        case "SetListeningLanguageBrick": return [.string]
        case "SayBubbleBrick": return [.speak]
        case "SayForBubbleBrick": return [.speak, .timeToWaitInSeconds]
        case "SetBackgroundBrick": return [.backgroundRequest]
        case "SetBackgroundAndWaitBrick": return [.backgroundRequest]
        case "FlashBrick": return []
        case "TapAtBrick": return [.xPosition, .yPosition]
        case "TapForBrick": return [.xPosition, .yPosition, .timeToWaitInSeconds]
        case "TouchAndSlideBrick": return [.xPosition, .yPosition, .xPositionChange, .yPositionChange, .timeToWaitInSeconds]
        case "WebRequestBrick": return [.webRequest]
        case "StoreCSVIntoUserListBrick": return [.storeCsvIntoUserlistColumn, .storeCsvIntoUserlistCsv]
        case "ForVariableFromToBrick": return [.forLoopFrom, .forLoopTo]
        case "SetLookBrick": return [.lookIndex]
        case "SceneStartBrick", "SceneTransitionBrick": return [.string]
        case "ArcBrick": return [.arcRadius, .degrees]
        case "GoThroughBrick": return [.goThroughX1, .goThroughY1, .goThroughX2, .goThroughY2]
        case "ShowTextBrick": return [.xPosition, .yPosition, .showtext]
        case "ShowTextColorSizeAlignmentBrick": return [.xPosition, .yPosition, .showtext, .size, .color]
        case "PlaySoundAndWaitBrick": return [.playSoundAt]
        case "PlayDrumForBeatsBrick": return [.playDrum, .beatsToPlayNote]
        case "ArduinoSendPWMValueBrick": return [.arduinoAnalogPinNumber, .arduinoAnalogPinValue]
        case "LegoEv3MotorMoveBrick": return [.legoEv3Speed]
        case "LegoNxtMotorMoveBrick": return [.legoNxtSpeed]
        case "LegoNxtMotorTurnAngleBrick": return [.legoNxtDegrees]
        case "PhiroMotorMoveBackwardBrick": return [.phiroSpeed, .phiroDurationInSeconds]
        case "PhiroMotorMoveForwardBrick": return [.phiroSpeed, .phiroDurationInSeconds]
        case "PhiroPlayToneBrick": return [.phiroDurationInSeconds]
        case "PhiroRGBLightBrick": return [.phiroLightRed, .phiroLightGreen, .phiroLightBlue]
        case "FadeParticleEffectBrick": return []
        case "ParticleEffectAdditivityBrick": return []
        case "StartCutBrick": return []
        case "StopCutBrick": return []
        case "StartEngraveBrick": return []
        case "StopEngraveBrick": return []
        case "StartPlotBrick": return []
        case "StopPlotBrick": return []
        default: return []
        }
    }
}


/// Concrete iOS brick models for Android hardware and motion bricks.
/// The nested enums retain the value names used by ActionFactory and archived projects.
public final class ArcBrick: AndroidCompatibleBrick {
    public enum Directions: String { case LEFT, RIGHT, CLOCKWISE, COUNTERCLOCKWISE }
    public required init() { super.init(androidTypeName: "ArcBrick") }
}

/// Clone the selected sprite, or the current sprite when no target is selected.
public final class CloneBrick: AndroidCompatibleBrick {
    public var objectToClone: Sprite?
    public var selectedItem: Sprite? {
        get { objectToClone }
        set { objectToClone = newValue }
    }
    public var selectedTargetName: String? {
        let archivedName = catrobatXMLArchive?[child: "iosCloneTargetName"]?.text ?? ""
        return objectToClone?.name ?? (archivedName.isEmpty ? nil : archivedName)
    }

    public func resetSpinner() {
        objectToClone = nil
        catrobatXMLArchive?.removeChildren(named: "objectToClone")
        catrobatXMLArchive?.setText("", forChild: "iosCloneTargetName")
    }

    public required init() {
        super.init(androidTypeName: "CloneBrick")
    }

    public override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        objectToClone = (other as? CloneBrick)?.objectToClone
    }

    public override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let storedName = catrobatXMLArchive?[child: "iosCloneTargetName"]?.text ?? ""
        let scene = ProjectManager.shared.currentProject?.sceneList.first {
            $0.spriteList.contains { $0 === sprite }
        }
        let archivedTarget = scene?.spriteList.first { $0.name == storedName }
        sequence.addAction(sprite.actionFactory.createCloneAction(objectToClone ?? archivedTarget ?? sprite))
    }
}

public final class LegoNxtMotorMoveBrick: AndroidCompatibleBrick {
    public enum Motor: String { case MOTOR_A, MOTOR_B, MOTOR_C, MOTOR_B_C }
    public required init() { super.init(androidTypeName: "LegoNxtMotorMoveBrick") }
}
public final class LegoNxtMotorStopBrick: AndroidCompatibleBrick {
    public enum Motor: String { case MOTOR_A, MOTOR_B, MOTOR_C, MOTOR_B_C, ALL_MOTORS }
    public required init() { super.init(androidTypeName: "LegoNxtMotorStopBrick") }
}
public final class LegoNxtMotorTurnAngleBrick: AndroidCompatibleBrick {
    public enum Motor: String { case MOTOR_A, MOTOR_B, MOTOR_C, MOTOR_B_C }
    public required init() { super.init(androidTypeName: "LegoNxtMotorTurnAngleBrick") }
}
public final class LegoEv3MotorMoveBrick: AndroidCompatibleBrick {
    public enum Motor: String { case MOTOR_A, MOTOR_B, MOTOR_C, MOTOR_D, MOTOR_B_C }
    public required init() { super.init(androidTypeName: "LegoEv3MotorMoveBrick") }
}
public final class LegoEv3MotorStopBrick: AndroidCompatibleBrick {
    public enum Motor: String { case MOTOR_A, MOTOR_B, MOTOR_C, MOTOR_D, MOTOR_B_C, ALL_MOTORS }
    public required init() { super.init(androidTypeName: "LegoEv3MotorStopBrick") }
}
public final class LegoEv3SetLedBrick: AndroidCompatibleBrick {
    public enum LedStatus: String { case GREEN, RED, ORANGE, OFF, GREEN_FLASHING, RED_FLASHING, ORANGE_FLASHING, GREEN_PULSE, RED_PULSE, ORANGE_PULSE }
    public required init() { super.init(androidTypeName: "LegoEv3SetLedBrick") }
}
public final class PhiroMotorMoveBackwardBrick: AndroidCompatibleBrick {
    public enum Motor: String { case MOTOR_LEFT, MOTOR_RIGHT, MOTOR_BOTH }
    public required init() { super.init(androidTypeName: "PhiroMotorMoveBackwardBrick") }
}
public final class PhiroMotorMoveForwardBrick: AndroidCompatibleBrick {
    public enum Motor: String { case MOTOR_LEFT, MOTOR_RIGHT, MOTOR_BOTH }
    public required init() { super.init(androidTypeName: "PhiroMotorMoveForwardBrick") }
}
public final class PhiroMotorStopBrick: AndroidCompatibleBrick {
    public enum Motor: String { case MOTOR_LEFT, MOTOR_RIGHT, MOTOR_BOTH }
    public required init() { super.init(androidTypeName: "PhiroMotorStopBrick") }
}
public final class PhiroPlayToneBrick: AndroidCompatibleBrick {
    public enum Tone: String { case TONE_1, TONE_2, TONE_3, TONE_4, TONE_5, TONE_6, TONE_7 }
    public required init() { super.init(androidTypeName: "PhiroPlayToneBrick") }
}
public final class PhiroRGBLightBrick: AndroidCompatibleBrick {
    public enum Eye: String { case LEFT, RIGHT, BOTH }
    public required init() { super.init(androidTypeName: "PhiroRGBLightBrick") }
}

public enum PhiroMotorType: String { case MOTOR_LEFT, MOTOR_RIGHT, MOTOR_BOTH }
public enum PhiroEyeType: String { case LEFT, RIGHT, BOTH }

public final class ArduinoSendPWMValueBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "ArduinoSendPWMValueBrick") }
}


public final class AskBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "AskBrick") }
}

public final class AskSpeechBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "AskSpeechBrick") }
}

public final class AssertUserListsBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "AssertUserListsBrick") }
}

public final class BackgroundRequestBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "BackgroundRequestBrick") }
}

public final class CameraBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "CameraBrick") }
}

public final class ChooseCameraBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "ChooseCameraBrick") }
}

public final class CopyLookBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "CopyLookBrick") }
}

public final class DeleteLookBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "DeleteLookBrick") }
}

public final class EditLookBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "EditLookBrick") }
}

public final class FadeParticleEffectBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "FadeParticleEffectBrick") }
}

public final class FlashBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "FlashBrick") }
}

public final class ForItemInUserListBrick: RepeatBrick, UserVariableSelectableBrick {
    public var userVariable: UserVariable?
    public required init() { super.init(); formulaMap.remove(AnyHashable(BrickField.timesToRepeat)) }
    public override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        userVariable = (other as? ForItemInUserListBrick)?.userVariable
    }

    public override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let loopSequence = ActionFactory.createScriptSequenceAction(sequence.script) as! ScriptSequenceAction
        let isLoopDelay = LoopUtil.checkLoopBrickForLoopDelay(self, sequence.script)
        for brick in nestedBricks where !brick.isCommentedOut {
            brick.addActionToSequenceIfAllowed(sprite: sprite, sequence: loopSequence)
        }
        let variable = userVariable ?? sprite.userVariables.first ?? UserVariable(name: "Элемент")
        if !sprite.userVariables.contains(where: { $0 === variable }) { sprite.addUserVariable(variable) }
        userVariable = variable
        let list = sprite.userLists.first ?? UserList(name: "Список")
        if sprite.userLists.isEmpty { sprite.addUserList(list) }
        sequence.addAction(sprite.actionFactory.createForItemInUserListAction(list, variable, loopSequence, isLoopDelay))
    }
}

public final class ForVariableFromToBrick: RepeatBrick, UserVariableSelectableBrick {
    public var userVariable: UserVariable?
    public required init() {
        super.init()
        formulaMap.remove(AnyHashable(BrickField.timesToRepeat))
        addAllowedBrickField(.forLoopFrom)
        addAllowedBrickField(.forLoopTo)
    }
    public override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        userVariable = (other as? ForVariableFromToBrick)?.userVariable
    }

    public override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        let loopSequence = ActionFactory.createScriptSequenceAction(sequence.script) as! ScriptSequenceAction
        let isLoopDelay = LoopUtil.checkLoopBrickForLoopDelay(self, sequence.script)
        for brick in nestedBricks where !brick.isCommentedOut {
            brick.addActionToSequenceIfAllowed(sprite: sprite, sequence: loopSequence)
        }
        let variable = userVariable ?? sprite.userVariables.first ?? UserVariable(name: "Счётчик")
        if !sprite.userVariables.contains(where: { $0 === variable }) { sprite.addUserVariable(variable) }
        userVariable = variable
        sequence.addAction(sprite.actionFactory.createForVariableFromToAction(
            sprite, sequence, variable, getFormulaWithBrickField(.forLoopFrom),
            getFormulaWithBrickField(.forLoopTo), loopSequence, isLoopDelay
        ))
    }
}

public final class GoToBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "GoToBrick") }
}

public final class GoThroughBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "GoThroughBrick") }
}

public final class HideTextBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "HideTextBrick") }
}

public final class JumpingSumoAnimationsBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "JumpingSumoAnimationsBrick") }
}

public final class JumpingSumoSoundBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "JumpingSumoSoundBrick") }
}

public final class LookRequestBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "LookRequestBrick") }
}

public final class NextLookBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "NextLookBrick") }
}

public final class OpenUrlBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "OpenUrlBrick") }
}

public final class PaintNewLookBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "PaintNewLookBrick") }
}

public final class ParameterizedBrick: BrickBaseType, ListSelectorBrick, CompositeBrick {
    public var userLists: [UserList] = []
    public var nestedBricks: [Brick] = []
    public var secondaryNestedBricks: [Brick] = []
    public var hasSecondaryList: Bool { false }
    public let parameterizedData = ParameterizedData()
    private var endBrickStorage: ParameterizedEndBrick?

    public var endBrick: ParameterizedEndBrick {
        if endBrickStorage == nil { endBrickStorage = ParameterizedEndBrick(parent: self) }
        return endBrickStorage!
    }

    public required init() { super.init() }

    public convenience init(parent: Brick?) {
        self.init()
        setParent(parent)
    }

    public func addBrick(_ brick: Brick) -> Bool {
        nestedBricks.append(brick)
        brick.setParent(self)
        return true
    }

    public func onUserListSelected(_ selected: [UserList], sprite: Sprite) {
        userLists = selected
        let project = ProjectManager.shared.currentProject
        for list in selected {
            let hasProjectVariable = project?.userVariables.contains(where: { $0.name == list.name }) == true
            let hasSpriteVariable = sprite.userVariables.contains(where: { $0.name == list.name })
            if !hasProjectVariable && !hasSpriteVariable {
                if project?.userLists.contains(where: { $0 === list }) == true {
                    project?.addUserVariable(UserVariable(name: list.name))
                } else {
                    sprite.addUserVariable(UserVariable(name: list.name))
                }
            }
        }
    }

    private func linkedPairs(sprite: Sprite) -> [(UserList, UserVariable)] {
        let project = ProjectManager.shared.currentProject
        return userLists.map { list in
            if let variable = project?.userVariables.first(where: { $0.name == list.name }) { return (list, variable) }
            if let variable = sprite.userVariables.first(where: { $0.name == list.name }) { return (list, variable) }
            let variable = UserVariable(name: list.name)
            if project?.userLists.contains(where: { $0 === list }) == true {
                project?.addUserVariable(variable)
            } else {
                sprite.addUserVariable(variable)
            }
            return (list, variable)
        }
    }

    public func deselectElements(_ deletedElements: [UserData]) {
        for element in deletedElements { userLists.removeAll { $0.name == element.name } }
    }

    public override func copyState(from other: BrickBaseType) {
        super.copyState(from: other)
        endBrickStorage = nil
        nestedBricks = []
        if let other = other as? ParameterizedBrick {
            userLists = other.userLists
            for child in other.nestedBricks { addBrick(child.clone()) }
        }
    }

    public override func consistsOfMultipleParts() -> Bool { true }
    public override func getAllParts() -> [Brick] { [self, endBrick] }

    public override func addToFlatList(_ bricks: inout [Brick]) {
        super.addToFlatList(&bricks)
        for child in nestedBricks { child.addToFlatList(&bricks) }
        bricks.append(endBrick)
    }

    public override func setParent(_ parent: Brick?) {
        super.setParent(parent)
        for child in nestedBricks { child.setParent(self) }
        endBrick.setParent(self)
    }

    public override var dragAndDropTargetList: [Brick] { nestedBricks }

    public override func removeChild(_ brick: Brick) -> Bool {
        if let index = nestedBricks.firstIndex(where: { $0 === brick }) {
            nestedBricks.remove(at: index)
            return true
        }
        for child in nestedBricks where child.removeChild(brick) { return true }
        return false
    }

    public override func addRequiredResources(_ resourcesSet: ResourcesSet) {
        super.addRequiredResources(resourcesSet)
        for child in nestedBricks { child.addRequiredResourcesIfAllowed(resourcesSet) }
        endBrick.addRequiredResourcesIfAllowed(resourcesSet)
    }

    public override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        if userLists.isEmpty { userLists = sprite.userLists }
        let repeated = ActionFactory.createScriptSequenceAction(sequence.script) as! ScriptSequenceAction
        let isLoopDelay = LoopUtil.checkLoopBrickForLoopDelay(self, sequence.script)
        for child in nestedBricks where !child.isCommentedOut {
            child.addActionToSequenceIfAllowed(sprite: sprite, sequence: repeated)
        }
        endBrick.addActionToSequenceIfAllowed(sprite: sprite, sequence: repeated)
        parameterizedData.reset()
        sequence.addAction(sprite.actionFactory.createRepeatParameterizedAction(
            sprite, parameterizedData, linkedPairs(sprite: sprite),
            getPositionInformation(), repeated, isLoopDelay
        ))
    }
}

public final class ParameterizedEndBrick: FormulaBrick {
    public var userList: UserList?

    public required init() {
        super.init()
        addAllowedBrickField(.assertLoopActual)
    }

    public convenience init(parent: ParameterizedBrick) {
        self.init()
        setParent(parent)
    }

    public override var brickID: UUID {
        return (parent as? ParameterizedBrick)?.brickID ?? super.brickID
    }

    public override func consistsOfMultipleParts() -> Bool { true }

    public override func getAllParts() -> [Brick] {
        return (parent as? ParameterizedBrick)?.getAllParts() ?? [self]
    }

    public override var dragAndDropTargetList: [Brick] {
        return (parent as? ParameterizedBrick)?.dragAndDropTargetList ?? []
    }

    public override var positionInDragAndDropTargetList: Int {
        return (parent as? ParameterizedBrick)?.positionInDragAndDropTargetList ?? -1
    }

    public override func addActionToSequence(sprite: Sprite, sequence: ScriptSequenceAction) {
        guard let parent = parent as? ParameterizedBrick else { return }
        let expected = userList ?? parent.userLists.first ?? sprite.userLists.first
        guard let expected else { return }
        sequence.addAction(sprite.actionFactory.createParameterizedAssertAction(
            sprite, sequence, getFormulaWithBrickField(.assertLoopActual),
            expected, parent.parameterizedData, getPositionInformation()
        ))
    }
}

public final class ParticleEffectAdditivityBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "ParticleEffectAdditivityBrick") }
}

public final class PlayDrumForBeatsBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "PlayDrumForBeatsBrick") }
}

public final class PlayNoteForBeatsBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "PlayNoteForBeatsBrick") }
}

public final class PlaySoundAndWaitBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "PlaySoundAndWaitBrick") }
}

public final class PlaySoundAtBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "PlaySoundAtBrick") }
}

public final class PointToBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "PointToBrick") }
}

public final class PreviousLookBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "PreviousLookBrick") }
}

public final class ReadVariableFromFileBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "ReadVariableFromFileBrick") }
}

public final class SaveLaserBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SaveLaserBrick") }
}

public final class SavePlotBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SavePlotBrick") }
}

public final class ShareLaserBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "ShareLaserBrick") }
}

public final class SharePlotBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SharePlotBrick") }
}

public final class SayBubbleBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SayBubbleBrick") }
}

public final class SayForBubbleBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SayForBubbleBrick") }
}

public final class SceneStartBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SceneStartBrick") }
}

public final class SceneTransitionBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SceneTransitionBrick") }
}

public final class SetBackgroundAndWaitBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetBackgroundAndWaitBrick") }
}

public final class SetBackgroundBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetBackgroundBrick") }
}

public final class SetBackgroundByIndexAndWaitBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetBackgroundByIndexAndWaitBrick") }
}

public final class SetBackgroundByIndexBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetBackgroundByIndexBrick") }
}

public final class SetCameraFocusPointBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetCameraFocusPointBrick") }
}

public final class SetGravityBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetGravityBrick") }
}

public final class SetInstrumentBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetInstrumentBrick") }
}

public final class SetListeningLanguageBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetListeningLanguageBrick") }
}

public final class SetLookBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetLookBrick") }
}

public final class SetNfcTagBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetNfcTagBrick") }
}

public final class SetParticleColorBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetParticleColorBrick") }
}

public final class SetPenColorBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetPenColorBrick") }
}

public final class SetThreadColorBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetThreadColorBrick") }
}

public final class SetVelocityBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "SetVelocityBrick") }
}

public final class ShowTextBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "ShowTextBrick") }
}

public final class ShowTextColorSizeAlignmentBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "ShowTextColorSizeAlignmentBrick") }
}

public final class StartCutBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "StartCutBrick") }
}

public final class StartEngraveBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "StartEngraveBrick") }
}

public final class StartListeningBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "StartListeningBrick") }
}

public final class StartPlotBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "StartPlotBrick") }
}

public final class StopCutBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "StopCutBrick") }
}

public final class StopEngraveBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "StopEngraveBrick") }
}

public final class StopPlotBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "StopPlotBrick") }
}

public final class StopScriptBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "StopScriptBrick") }
}

public final class StopSoundBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "StopSoundBrick") }
}

public final class StoreCSVIntoUserListBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "StoreCSVIntoUserListBrick") }
}

public final class TapAtBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "TapAtBrick") }
}

public final class TapForBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "TapForBrick") }
}

public final class TouchAndSlideBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "TouchAndSlideBrick") }
}

public final class WebRequestBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "WebRequestBrick") }
}

public final class WriteEmbroideryToFileBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "WriteEmbroideryToFileBrick") }
}

public final class WriteVariableToFileBrick: AndroidCompatibleBrick {
    public required init() { super.init(androidTypeName: "WriteVariableToFileBrick") }
}
