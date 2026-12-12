using Swallow.Windows.Contracts;

namespace Swallow.Windows.Infrastructure.Storage;

public sealed class OutputStore : IOutputStore
{
    public string ImagesFolder
    {
        get
        {
            var pictures = Environment.GetFolderPath(Environment.SpecialFolder.MyPictures);
            if (string.IsNullOrWhiteSpace(pictures))
            {
                pictures = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Pictures");
            }

            return Path.Combine(pictures, "Swallow");
        }
    }

    public string VideosFolder
    {
        get
        {
            var videos = Environment.GetFolderPath(Environment.SpecialFolder.MyVideos);
            if (string.IsNullOrWhiteSpace(videos))
            {
                videos = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Videos");
            }

            return Path.Combine(videos, "Swallow");
        }
    }

    public string SaveScreenshot(byte[] png)
    {
        Directory.CreateDirectory(ImagesFolder);
        var stamp = DateTime.Now.ToString("yyyy-MM-dd_HH-mm-ss");
        var path = Path.Combine(ImagesFolder, $"Swallow_{stamp}.png");
        var index = 2;
        while (File.Exists(path))
        {
            path = Path.Combine(ImagesFolder, $"Swallow_{stamp}_{index++}.png");
        }

        File.WriteAllBytes(path, png);
        return path;
    }

    public string CreateRecordingPath(string extension)
    {
        Directory.CreateDirectory(VideosFolder);
        var normalized = extension.StartsWith('.') ? extension : "." + extension;
        var stamp = DateTime.Now.ToString("yyyy-MM-dd_HH-mm-ss");
        var path = Path.Combine(VideosFolder, $"Swallow_{stamp}{normalized}");
        var index = 2;
        while (File.Exists(path))
        {
            path = Path.Combine(VideosFolder, $"Swallow_{stamp}_{index++}{normalized}");
        }

        return path;
    }
}
