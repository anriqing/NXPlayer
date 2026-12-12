import { router } from '@kit.ArkUI';
import { NavigationRoutes } from '../common/NavigationRoutes';

@Entry
@Component
struct Index {
  @State message: string = 'Hello World';

  build() {
    Column({ space: 12 }) {
      Text(this.message)
        .id('HelloWorld')
        .fontSize($r('app.float.page_text_font_size'))
        .fontWeight(FontWeight.Bold)
      // Temporary entry for SMB candidate measurement (M0); removed after selection.
      Button('Open SMB spike')
        .onClick(() => {
          router.pushUrl({ url: NavigationRoutes.DEBUG_SMB });
        })
    }
    .height('100%')
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }
}
