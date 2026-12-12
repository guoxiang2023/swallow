namespace Swallow.Windows.Contracts;

public interface IOutputStore
{
    string ImagesFolder { get; }
    string VideosFolder { get; }
    string SaveScreenshot(byte[] png);
    string CreateRecordingPath(string extension);
}
