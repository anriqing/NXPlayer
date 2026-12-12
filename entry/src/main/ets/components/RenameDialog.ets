import { AppTheme } from '../service/theme/AppTheme';

// Rename input dialog. The caller performs the actual rename and rejects with a
// user-facing message; the dialog stays open on failure.
@Component
export struct RenameDialog {
  @Link show: boolean;
  currentName: string = '';
  onConfirm: (name: string) => Promise<void> = async (name: string) => {};
  onCancel: () => void = () => {};
  @State text: string = '';
  @State errorText: string = '';
  @State working: boolean = false;
  @StorageProp('isDark') isDark: boolean = false;

  aboutToAppear(): void {
    this.text = this.currentName;
    this.errorText = '';
  }

  private validate(): string {
    const name = this.text.trim();
    if (name === '') {
      return '名称不能为空';
    }
    if (name === '.' || name === '..') {
      return '名称无效';
    }
    if (name.includes('/') || name.includes('\\')) {
      return '名称不能包含斜杠';
    }
    if (name.length > 255) {
      return '名称过长';
    }
    return '';
  }

  private async submit(): Promise<void> {
    const error = this.validate();
    if (error !== '') {
      this.errorText = error;
      return;
    }
    if (this.working) {
      return;
    }
    this.working = true;
    try {
      await this.onConfirm(this.text.trim());
      this.show = false;
    } catch (e) {
      this.errorText = (e as Error).message === '' ? '重命名失败' : (e as Error).message;
    } finally {
      this.working = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      Text('重命名').fontSize(18).fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.colors(this.isDark).textPrimary)
      TextInput({ text: this.text })
        .onChange((value: string) => {
          this.text = value;
          this.errorText = '';
        })
      if (this.errorText !== '') {
        Text(this.errorText).fontSize(12)
          .fontColor(AppTheme.colors(this.isDark).danger).width('100%')
      }
      Row({ space: 12 }) {
        Button('取消').layoutWeight(1).enabled(!this.working).onClick(() => this.onCancel())
        Button('确定').layoutWeight(1).enabled(!this.working).onClick(() => {
          this.submit().catch((err: Error) => {
            this.errorText = err.message;
          });
        })
      }.width('100%')
    }
    .padding(20)
    .width('86%')
    .backgroundColor(AppTheme.colors(this.isDark).surface)
    .borderRadius(12)
  }
}
