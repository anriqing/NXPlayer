import { Chapter } from '../model/Types';
import { TimeFormat } from '../utils/TimeFormat';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';

@Component
export struct ChapterSheet {
  @Prop chapters: Chapter[] = [];
  @Prop currentIndex: number = -1;
  @Prop loading: boolean = false;
  onSeek: (ms: number) => void = (ms: number) => {};
  onClose: () => void = () => {};
  @StorageProp('isDark') isDark: boolean = false;

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('章节').fontSize(18).fontWeight(FontWeight.Bold)
          .fontColor(this.colors().textPrimary).layoutWeight(1)
        Button('关闭').onClick(() => this.onClose())
      }.width('100%')

      if (this.loading) {
        Column({ space: 8 }) {
          LoadingProgress().width(32).height(32)
          Text('正在读取章节…').fontSize(12).fontColor(this.colors().textSecondary)
        }
        .width('100%').height(160).justifyContent(FlexAlign.Center)
      } else if (this.chapters.length === 0) {
        Text('该文件没有章节').fontSize(13).fontColor(this.colors().textSecondary)
          .width('100%').height(120).textAlign(TextAlign.Center)
      } else {
        List({ space: 6 }) {
          ForEach(this.chapters, (chapter: Chapter, index: number) => {
            ListItem() {
              Row({ space: 12 }) {
                Text(TimeFormat.duration(chapter.startMs)).fontSize(12)
                  .fontColor(this.colors().textSecondary).width(64)
                Text(chapter.title === '' ? `第 ${index + 1} 章` : chapter.title)
                  .fontSize(14).fontColor(this.colors().textPrimary).layoutWeight(1)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .padding(10)
              .backgroundColor(index === this.currentIndex ? this.colors().accentSoft : '#00000000')
              .borderRadius(6)
            }.onClick(() => {
              this.onSeek(chapter.startMs);
              this.onClose();
            })
          }, (chapter: Chapter, index: number) => `${index}-${chapter.startMs}`)
        }
        .height(300)
        .width('100%')
      }
    }
    .padding(20)
    .width('90%')
    .backgroundColor(this.colors().surface)
    .borderRadius(12)
  }
}
