using System;
using System.Windows.Forms;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        try
        {
            MaskMapBuilder.Run();
        }
        catch (Exception ex)
        {
            MessageBox.Show(ex.Message, "HDRP Mask Map Builder",
                MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
